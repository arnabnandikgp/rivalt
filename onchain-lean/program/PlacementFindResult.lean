import PlacementSeekComplete
import LaneEndFind

namespace Program.PlacementFindResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch GovernInput
open AccountImage (KeyAt)
open CollectSequence (bind refused)
variable {s t u : SvmState} {dest buf n pid m id : Ptr} {k : Key} {b : UInt8} {used : Nat}

def result (dest : Ptr) : SvmStep Ptr → Option (Key × UInt8)
  | .ok code v =>
    if code == 0 then some (BankWire.identity (readPubkey v dest),v.readU8 (dest+32)) else none
  | .err _ _ => none

def find (buf n pid dest : Ptr) : SolanaM UInt8 := do
  Owner.check ((← tryFindProgramAddress buf n pid dest (dest+32)) == 0)
  loadU8 dest 32

theorem returned (fr : Frame s t used) (fit : dest.toNat+33 ≤ s.stackSp.toNat)
    (ok : result dest (tryFindProgramAddress buf n pid dest (dest+32) t) = some (k,b)) :
    ∃ v, find buf n pid dest t = .ok b v ∧ KeyAt v dest k ∧
      v.readU8 (dest+32) = b ∧ Frame s v used := by
  have lim := s.stackSp.toNat_lt
  have pos : (dest+32).toNat = dest.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  cases step : tryFindProgramAddress buf n pid dest (dest+32) t with
  | err c v => rw [step] at ok;contradiction
  | ok code v =>
    rw [step] at ok
    by_cases z : code = 0
    · subst code
      have eq : (BankWire.identity (readPubkey v dest),v.readU8 (dest+32)) = (k,b) :=
        Option.some.inj ok
      obtain ⟨a,c⟩ := Prod.mk.inj eq
      refine ⟨v,?_,LaneEndFind.keyAt (by omega) a,c,
        LaneEndFind.returned fr (by omega) (by omega) step⟩
      rw [find,bind step,← c];rfl
    · simp [result,z] at ok

theorem missing
    (no : result dest (tryFindProgramAddress buf n pid dest (dest+32) t) = none) :
    ∃ code u, find buf n pid dest t = .err code u := by
  cases step : tryFindProgramAddress buf n pid dest (dest+32) t with
  | err c v => exact ⟨c,v,refused step _⟩
  | ok code v =>
    have nz : code ≠ 0 := by intro eq;subst code;rw [step] at no;contradiction
    rw [find,bind step,beq_eq_false_iff_ne.mpr nz]
    exact ⟨_,v,rfl⟩

end Program.PlacementFindResult
