import BankSendReceipt

namespace Program.BankSendCanonical
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport BankSendShape BankOutcome
open OwnerMove (amount)
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}

structure Environment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  ownerEnv : BankOwner.Environment s p xs len r
  context : ∀ a b d, xs = [a,b,d] → BankChildShape.Context s p a b d len r
  service : ∀ a b d, xs = [a,b,d] → BankTriple.Input s p a b d len r → d.dataLen.toNat = 1698 →
    BankLinked.MarginService s p a b d len r
  aligned : s.stackSp.toNat % 8 = 0
  space : 240+208 < s.stackSp.toNat

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (r : Runtime) (keys : Nat → Key) :=
  let data := args (message s p xs len)
  16 ≤ len ∧ BankAlias.Distinct keys 3 ∧
  ∃ a b d, xs = [a,b,d] ∧ b.dataLen.toNat = 1698 ∧ d.dataLen.toNat = 1698 ∧
    (owner s p a b d).account.key = keys 0 ∧ (margin s p a b d).account.key = keys 1 ∧
    (target s p a b d).account.key = keys 2 ∧
    BankSendEffect.allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)
      (amount data)

structure Effect (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  signer : a.isSigner ≠ 0
  writable : b.isWritable ≠ 0 ∧ d.isWritable ≠ 0
  receipt : let data := args (message s p [a,b,d] len)
            ∃ e, BankTripleReceipt.Decoded data s t p a b d len r [e] ∧
              OwnerContract.Sent r (clock s) (owner s p a b d) (margin s p a b d) (target s p a b d)
                (amount data) ([owner s p a b d,margin t p a b d,target t p a b d],[e])
  rent : ∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)
  ledger : let data := args (message s p [a,b,d] len)
           BankSendEffect.Effect (margin s p a b d) (target s p a b d)
             (margin t p a b d) (target t p a b d) (amount data)

variable (env : Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (op : (message s p xs len).take 8 = tag)
include env serial size op

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    Request s p xs len r keys ∧ ∃ a b d, xs = [a,b,d] ∧ Effect s t p a b d len r := by
  by_cases count : xs.length = 3
  · obtain ⟨a,b,d,rfl⟩ := BankChildCanonical.three count
    have h := env.context a b d rfl
    rcases resolved h size op (env.service a b d rfl) with refused|⟨input,width,_,long,sign,writes⟩
    · obtain ⟨_,_,err,_⟩ := refused
      rw [ok] at err
      contradiction
    obtain ⟨dist,names⟩ := BankWireTriple.names input serial
    have addr := env.service a b d rfl input width
    have terms := (BankSendReceipt.decision size input width env.space env.aligned addr op long).mp ⟨t,ok⟩
    obtain ⟨receipt,rent,ledger⟩ :=
      BankSendReceipt.committed size input width env.space env.aligned addr op long ok
    exact ⟨⟨long,dist,a,b,d,rfl,input.size,width,names.1,names.2.1,names.2.2,terms⟩,
      a,b,d,rfl,sign,writes,receipt,rent,ledger⟩
  obtain ⟨_,_,err,_⟩ := BankWireThree.denied env.ownerEnv size (.inr (.inr (.inl op))) count
  rw [ok] at err
  contradiction

theorem decision : GovernProof.Success (OwnerWire.entry p s) ↔ Request s p xs len r keys := by
  constructor
  · rintro ⟨_,ok⟩
    exact (committed env serial size op ok).1
  rintro ⟨long,distinct,a,b,d,rfl,bw,dw,_,_,_,terms⟩
  have orig := (BankAlias.distinct serial).mpr distinct
  have h := env.context a b d rfl
  have input : BankTriple.Input s p a b d len r :=
    ⟨h.wire,orig 0 (by simp),orig 1 (by simp),orig 2 (by simp),bw,h.receiver,
      Nat.le_trans (by decide) h.space,h.below,h.service (orig 0 (by simp)) (orig 1 (by simp))
        (orig 2 (by simp)) bw⟩
  exact (BankSendReceipt.decision size input dw env.space env.aligned
    (env.service a b d rfl input dw) op long).mpr terms

theorem refused : ¬ Request s p xs len r keys ↔ Refused s p := by
  rw [← decision env serial size op]
  constructor
  · intro no
    by_cases count : xs.length = 3
    · obtain ⟨a,b,d,rfl⟩ := BankChildCanonical.three count
      rcases resolved (env.context a b d rfl) size op (env.service a b d rfl) with failed|⟨input,width,init,long,_⟩
      · exact failed
      exact (BankSendReceipt.refusal size input width env.space env.aligned
        (env.service a b d rfl input width) op long init no).1
    exact BankWireThree.denied env.ownerEnv size (.inr (.inr (.inl op))) count
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

theorem complete :
    (Request s p xs len r keys ↔ ∃ t a b d, OwnerWire.entry p s = .ok () t ∧
      xs = [a,b,d] ∧ Effect s t p a b d len r) ∧
    (¬ Request s p xs len r keys ↔ Refused s p) := by
  refine ⟨⟨?_,?_⟩,refused env serial size op⟩
  · intro yes
    obtain ⟨t,ok⟩ := (decision env serial size op).mpr yes
    obtain ⟨a,b,d,eq,out⟩ := (committed env serial size op ok).2
    exact ⟨t,a,b,d,ok,eq,out⟩
  rintro ⟨_,_,_,_,ok,_⟩
  exact (committed env serial size op ok).1

end Program.BankSendCanonical
