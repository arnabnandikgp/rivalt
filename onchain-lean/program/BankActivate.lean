import BankObsolete
import ActivateEntry

namespace Program.BankActivate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankServices
variable {s t u v : SvmState} {p len q : Ptr} {xs ys : List SerializedAccSpec}
    {e env : Governance.Env} {x : ActivateAdmission.Slots} {r : ActivateAdmission.Rows} {ix : Bytes}

/-! A current revision alone cannot reopen a market. The snapshot must
still be live, outside settlement and able to advance both counters. -/
def Current (c : RiskWire.Clock) (a : Raw) (revision : UInt64) :=
  let slot := read a.data 119 8
  let stamp := RiskWire.signed a.data 127 8
  let price := RiskWire.signed a.data 135 16
  let index := RiskWire.signed a.data 181 16
  (byte a 10 = 1 ∨ byte a 10 = 2) ∧ 0 < word a 230 ∧ word a 169 = revision ∧
    slot ≤ c.slot ∧ c.slot ≤ slot+4000 ∧ 0 ≤ stamp ∧ stamp ≤ c.time ∧ c.time ≤ stamp+600 ∧
    c.time < RiskWire.signed a.data 205 8 ∧ byte a 213 = 0 ∧ 0 < word a 214 ∧
    0 < price ∧ price ≤ 10^15 ∧ -(10^21) ≤ index ∧ index ≤ 10^21 ∧
    read a.data 179 2 < 10000 ∧ read a.data 179 2 ≤ read a.data 177 2 ∧ read a.data 177 2 ≤ 10000

theorem live (c : RiskWire.Clock) (a : Raw) (n : UInt64) :
    Activation.ordinary c a n = true ↔ Current c a n := by
  simp only [Activation.ordinary,Current,Portfolio.within,Portfolio.priceLimit,
    Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,RiskWire.live_iff,and_assoc]

def Rule (e : Env) (r : ActivateAdmission.Rows) (ix : Bytes) :=
  ActivateAdmission.Allowed e r ∧ (byte r.st 50 = 0 ∨ byte r.st 50 = 3) ∧
    word r.st 42 = ActivateInput.rev ix ∧ Current e.clock r.a (ActivateInput.rev ix) ∧
    (word r.st 42).toNat+1 < 2^64 ∧ (word r.a 230).toNat+1 < 2^64

theorem successor (a : UInt64) : (∃ b : UInt64, b.toNat = a.toNat+1) ↔ a.toNat+1 < 2^64 := by
  constructor
  · rintro ⟨b,eq⟩
    rw [← eq]
    exact b.toNat_lt
  · intro h
    exact ⟨UInt64.ofNatLT _ h,rfl⟩

variable {full : Ptr} (h : ActivateInput.Linked u q ys full x env r ix)
include h

theorem decision : GovernProof.Success (Activate.entry q u) ↔ Rule env r ix := by
  rw [GovernProof.Success,ActivateEntry.accepted h]
  constructor
  · rintro ⟨st,a,yes⟩
    obtain ⟨allowed,ok⟩ := (ActivateInput.host h.head h.len ..).mp yes
    obtain ⟨status,rev,ordinary,n,seq,one,two,_⟩ := Activation.activate_iff.mp ok
    exact ⟨allowed,status,rev,(live ..).mp ordinary,by rw [rev];exact (successor _).mp ⟨n,one⟩,
      (successor _).mp ⟨seq,two⟩⟩
  · rintro ⟨allowed,status,rev,ordinary,room,more⟩
    rw [rev] at room
    obtain ⟨n,one⟩ := (successor _).mpr room
    obtain ⟨seq,two⟩ := (successor _).mpr more
    exact ⟨_,_,(ActivateInput.host h.head h.len ..).mpr ⟨allowed,Activation.activate_iff.mpr
      ⟨status,rev,(live ..).mpr ordinary,n,seq,one,two,rfl,rfl⟩⟩⟩

theorem refusal (no : ¬ Rule env r ix) :
    ∃ code post, Activate.entry q u = .err code post ∧
      OwnerReceipt.visible u (Activate.entry q u) = u :=
  BankShape.rollback (fun ok => no ((decision h).mp ok))

theorem stale (runtime : RuntimeInput s p xs len e) (many : 5 ≤ xs.length)
    (edit : Govern.entry p s = .ok () t)
    (current : word r.st 42 = word (row t p xs 4) 42)
    (prior : word r.a 169 = word (row s p xs 4) 42 ∨
      ActivateInput.rev ix = word (row s p xs 4) 42) :
    ∃ code post, Activate.entry q u = .err code post ∧
      OwnerReceipt.visible u (Activate.entry q u) = u := by
  apply refusal h
  rintro ⟨_,_,rev,ordinary,_⟩
  apply BankSequence.invalidates runtime many edit
  rw [← current,rev]
  rcases prior with old|old
  · exact old.symm.trans ordinary.2.2.1
  · exact old.symm

theorem held (blocked : byte r.a 213 ≠ 0 ∨ 2^64 ≤ (word r.a 230).toNat+1 ∨
    2^64 ≤ (word r.st 42).toNat+1) :
    ∃ code post, Activate.entry q u = .err code post ∧
      OwnerReceipt.visible u (Activate.entry q u) = u := by
  apply refusal h
  rintro ⟨_,_,_,ordinary,left,right⟩
  rcases blocked with no|no|no
  · exact no ordinary.2.2.2.2.2.2.2.2.2.1
  · exact Nat.not_lt_of_ge no right
  · exact Nat.not_lt_of_ge no left

end Program.BankActivate
