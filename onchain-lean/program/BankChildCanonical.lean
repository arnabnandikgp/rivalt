import BankChildAttempt

namespace Program.BankChildCanonical
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport BankChildReceipt
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}

structure Environment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  ownerEnv : BankOwner.Environment s p xs len r
  context : ∀ a b d, xs = [a,b,d] → BankChildShape.Context s p a b d len r
  service : ∀ a b d, xs = [a,b,d] → BankTriple.Input s p a b d len r → d.dataLen.toNat = 157 →
    BankLinked.ChildService s p a b d len r

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Runtime) (keys : Nat → Key) :=
  BankAlias.Distinct keys 3 ∧ ∃ a b d, xs = [a,b,d] ∧ b.dataLen.toNat = 1698 ∧
    d.dataLen.toNat = 157 ∧ (owner s p a b d).account.key = keys 0 ∧
    (margin s p a b d).account.key = keys 1 ∧ (target s p a b d).account.key = keys 2 ∧
    allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)

structure Effect (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  signer : a.isSigner ≠ 0
  writable : b.isWritable ≠ 0 ∧ d.isWritable ≠ 0
  receipt : BankTripleReceipt.Decoded OwnerClose.tag s t p a b d len r []
  rent : ∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)
  exit : BankChildExit.Effect (margin s p a b d) (target s p a b d)
    (margin t p a b d) (target t p a b d)

theorem three (count : xs.length = 3) : ∃ a b d, xs = [a,b,d] := by
  match xs with
  | [a,b,d] => exact ⟨a,b,d,rfl⟩
  | [] | [_] | [_,_] | _::_::_::_::_ => simp at count

variable (env : Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerClose.tag)
include env serial size tag

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    Request s p xs r keys ∧ ∃ a b d, xs = [a,b,d] ∧ Effect s t p a b d len r := by
  by_cases n : xs.length = 3
  · obtain ⟨a,b,d,rfl⟩ := three n
    have h := env.context a b d rfl
    have req := BankChildReceipt.request size tag
    obtain ⟨input,width,sign,writes⟩ := BankChildShape.headers h req (childTag tag) ok
    obtain ⟨dist,names⟩ := BankWireTriple.names input serial
    have addr := env.service a b d rfl input width
    have terms := (BankChildReceipt.decision size input width h.space addr tag).mp ⟨t,ok⟩
    obtain ⟨image,rent,exit⟩ := BankChildReceipt.committed size input width h.space addr tag ok
    exact ⟨⟨dist,a,b,d,rfl,input.size,width,names.1,names.2.1,names.2.2,terms⟩,
      a,b,d,rfl,sign,writes,image,rent,exit⟩
  obtain ⟨_,_,err,_⟩ := BankWireThree.denied env.ownerEnv size (.inl tag) n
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
  exact (BankChildReceipt.decision size input dw h.space (env.service a b d rfl input dw) tag).mpr terms

theorem refused : ¬ Request s p xs r keys ↔ Refused s p := by
  rw [← decision env serial size tag]
  constructor
  · intro no
    by_cases n : xs.length = 3
    · obtain ⟨a,b,d,rfl⟩ := three n
      obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
      have h := env.context a b d rfl
      have silent := BankChildAttempt.silent h.wire h.below rfl size tag
      rw [err] at silent
      exact ⟨code,u,err,silent,visible⟩
    exact BankWireThree.denied env.ownerEnv size (.inl tag) n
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

end Program.BankChildCanonical
