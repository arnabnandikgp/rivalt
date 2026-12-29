import BankAttachEffect

namespace Program.BankAttachCanonical
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport BankAttachOrder
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}

/-- A well-formed starting portfolio and the bank's address services.
No signature, privilege, eligibility, membership or capacity decision
is assumed. Market records are ordinary data accounts. -/
structure Environment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  ownerEnv : BankOwner.Environment s p xs len r
  context : ∀ a b d, xs = [a,b,d] → BankChildShape.Context s p a b d len r
  passive : ∀ a b d, xs = [a,b,d] → BankTriple.Input s p a b d len r → d.dataLen.toNat = 83 →
    d.isExecutable = 0
  sorted : ∀ a b d, xs = [a,b,d] → BankTriple.Input s p a b d len r →
    (Venue.Membership.slots (margin s p a b d)).Pairwise Venue.Membership.before
  address : ∀ a b d, xs = [a,b,d] → BankTriple.Input s p a b d len r → d.dataLen.toNat = 83 →
    ∀ t, OwnerThree.Checked s t p [a,b,d] len →
      r.derive (.market (OwnerAdmission.target (target s p a b d))) (byte (target s p a b d) 9) =
        Address.market t (OwnerAdmission.marketAcc p [a,b,d]) (OwnerPair.program p [a,b,d] len)

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Runtime) (keys : Nat → Key) :=
  BankAlias.Distinct keys 3 ∧ ∃ a b d, xs = [a,b,d] ∧ b.dataLen.toNat = 1698 ∧
    d.dataLen.toNat = 83 ∧ (owner s p a b d).account.key = keys 0 ∧
    (margin s p a b d).account.key = keys 1 ∧ (target s p a b d).account.key = keys 2 ∧
    BankAttachEffect.allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)

structure Effect (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  signer : a.isSigner ≠ 0
  writable : b.isWritable ≠ 0
  receipt : BankTripleReceipt.Decoded tag s t p a b d len r []
  market : target t p a b d = target s p a b d
  quiet : traceOf t = traceOf s
  rent : ∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)
  ledger : BankAttachEffect.Effect (margin s p a b d) (target s p a b d) (margin t p a b d)

theorem linked {a b d : SerializedAccSpec} (env : Environment s p [a,b,d] len r)
    (size : 8 ≤ len) (op : (message s p [a,b,d] len).take 8 = tag)
    (input : BankTriple.Input s p a b d len r) (width : d.dataLen.toNat = 83) :
    BankAttach.Request s p a b d len r :=
  ⟨input,size,op,width,env.passive a b d rfl input width,
    Nat.le_trans (by decide) (env.context a b d rfl).space,env.sorted a b d rfl input,
    env.address a b d rfl input width⟩

variable (env : Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = BankAttachOrder.tag)
include env serial size tag

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    Request s p xs r keys ∧ ∃ a b d, xs = [a,b,d] ∧ Effect s t p a b d len r := by
  by_cases n : xs.length = 3
  · obtain ⟨a,b,d,rfl⟩ := BankChildCanonical.three n
    have h := env.context a b d rfl
    obtain ⟨input,width,sign,writes⟩ := BankAttachShape.headers h size tag ok
    obtain ⟨dist,names⟩ := BankWireTriple.names input serial
    have req := linked env size tag input width
    have terms := (BankAttachEffect.decision req).mp ⟨t,ok⟩
    obtain ⟨image,market,quiet,rent,ledger⟩ := BankAttachEffect.committed req ok
    exact ⟨⟨dist,a,b,d,rfl,input.size,width,names.1,names.2.1,names.2.2,terms⟩,
      a,b,d,rfl,sign,writes,image,market,quiet,rent,ledger⟩
  obtain ⟨_,_,err,_⟩ := BankWireThree.denied env.ownerEnv size (.inr (.inl tag)) n
  rw [ok] at err
  contradiction

theorem decision : GovernProof.Success (OwnerWire.entry p s) ↔ Request s p xs r keys := by
  constructor
  · rintro ⟨_,ok⟩
    exact (committed env serial size tag ok).1
  rintro ⟨distinct,a,b,d,rfl,bw,dw,_,_,_,terms⟩
  have orig := (BankAlias.distinct serial).mpr distinct
  have h := env.context a b d rfl
  have input : BankTriple.Input s p a b d len r :=
    ⟨h.wire,orig 0 (by simp),orig 1 (by simp),orig 2 (by simp),bw,h.receiver,
      Nat.le_trans (by decide) h.space,h.below,h.service (orig 0 (by simp)) (orig 1 (by simp))
        (orig 2 (by simp)) bw⟩
  exact (BankAttachEffect.decision (linked env size tag input dw)).mpr terms

theorem refused : ¬ Request s p xs r keys ↔ Refused s p := by
  rw [← decision env serial size tag]
  constructor
  · intro no
    by_cases count : xs.length = 3
    · obtain ⟨code,w,err,visible⟩ := BankShape.rollback (s := s) no
      have quiet := BankAttachShape.trace env.ownerEnv.wire size tag count
      rw [err] at quiet
      exact ⟨code,w,err,quiet,visible⟩
    exact BankWireThree.denied env.ownerEnv size (.inr (.inl tag)) count
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

theorem complete :
    (Request s p xs r keys ↔ ∃ t a b d, OwnerWire.entry p s = .ok () t ∧
      xs = [a,b,d] ∧ Effect s t p a b d len r) ∧
    (¬ Request s p xs r keys ↔ Refused s p) := by
  refine ⟨⟨?_,?_⟩,refused env serial size tag⟩
  · intro yes
    obtain ⟨t,ok⟩ := (decision env serial size tag).mpr yes
    obtain ⟨a,b,d,eq,out⟩ := (committed env serial size tag ok).2
    exact ⟨t,a,b,d,ok,eq,out⟩
  rintro ⟨_,_,_,_,ok,_⟩
  exact (committed env serial size tag ok).1

end Program.BankAttachCanonical
