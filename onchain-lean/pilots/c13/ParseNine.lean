import Route
import LeanSVM.Verify.InputCpiSpecs

set_option autoImplicit false
namespace Pilot.RouteProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Pilot.Before Pilot.CallProof Pilot.Visits

variable {s : SvmState} {specs : List SerializedAccSpec} {ixLen : UInt64}

theorem parseNine (h : ValidSerializedInput s ACC_MEM_LO specs ixLen) (enough : 9 ≤ specs.length) :
    Input.parse9 ACC_MEM_LO s =
      .ok (accPtr ACC_MEM_LO specs 0,
           accPtr ACC_MEM_LO specs 1,
           accPtr ACC_MEM_LO specs 2,
           accPtr ACC_MEM_LO specs 3,
           accPtr ACC_MEM_LO specs 4,
           accPtr ACC_MEM_LO specs 5,
           accPtr ACC_MEM_LO specs 6,
           accPtr ACC_MEM_LO specs 7,
           accPtr ACC_MEM_LO specs 8,
           { ptr := afterAccsPtr ACC_MEM_LO specs + 8, len := ixLen },
           afterAccsPtr ACC_MEM_LO specs + 8 + ixLen) s := by
  have limit := h.lenLt64
  have ge : (9 : UInt64) ≤ UInt64.ofNat specs.length := by
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_ofNat', Nat.mod_eq_of_lt limit]
    exact enough
  have start : accPtr ACC_MEM_LO specs 0 = Input.firstAccount ACC_MEM_LO := by
    unfold accPtr Input.firstAccount
    have z : accOffsetNat specs 0 = 0 := by cases specs <;> rfl
    rw [z]; rfl
  have sub : UInt64.ofNat specs.length - 9 = UInt64.ofNat (specs.length - 9) := by
    apply UInt64.toNat_inj.mp
    rw [UInt64.toNat_sub_of_le _ _ ge, UInt64.toNat_ofNat', Nat.mod_eq_of_lt limit,
      UInt64.toNat_ofNat', Nat.mod_eq_of_lt (by omega)]
    rfl
  unfold Input.parse9 Input.numAccounts
  simp only [bind_ok_iff, rawLoadU64_ok_iff, require_ok_iff, pure_ok_iff]
  refine ⟨UInt64.ofNat specs.length, s, ⟨h.numAccsEq.symm, rfl⟩,
    (), s, ⟨by simpa using ge, rfl⟩,
    accPtr ACC_MEM_LO specs 1, s, by rw [← start]; exact h.nextCursor_at (k := 0) (by omega),
    accPtr ACC_MEM_LO specs 2, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 3, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 4, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 5, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 6, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 7, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 8, s, h.nextCursor_at (by omega),
    accPtr ACC_MEM_LO specs 9, s, h.nextCursor_at (by omega),
    afterAccsPtr ACC_MEM_LO specs, s, by rw [sub]; exact h.skipAccounts_valid 9 enough,
    ixLen, s, ⟨h.ixLenEq.symm, rfl⟩, ?_, rfl⟩
  rw [start]

def Fresh (s : SvmState) (specs : List SerializedAccSpec) (a : Ptr) : Prop :=
  ∃ i, i < specs.length ∧ dupAt specs i = false ∧ a = accPtr ACC_MEM_LO specs i ∧
    s.mem a = ABI.nonDupMarker

theorem accounts (h : ValidSerializedInput s ACC_MEM_LO specs ixLen)
    (slots : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs)
    {a b c d tok : Ptr}
    (ha : Fresh s specs a) (hb : Fresh s specs b) (hc : Fresh s specs c)
    (hd : Fresh s specs d) (ht : Fresh s specs tok) : Accounts [a,b,c,d,tok] s := by
  have every (p : Ptr) (mem : p ∈ [a,b,c,d,tok]) : Fresh s specs p := by
    simp only [List.mem_cons, List.not_mem_nil, or_false] at mem
    rcases mem with rfl | rfl | rfl | rfl | rfl <;> assumption
  refine ⟨?_, ?_, ?_⟩
  · rw [slots]
    exact slot_of_valid h
  · intro p hp
    obtain ⟨i, hi, ni, rfl, _⟩ := every p hp
    exact (parsed_account h hi ni slots).1
  · intro p hp q hq
    obtain ⟨i, hi, ni, rfl, _⟩ := every p hp
    obtain ⟨j, hj, nj, rfl, _⟩ := every q hq
    exact parsed_apart h hi hj ni nj slots

variable [GuardCode]

theorem freshBind {i : Nat} {k : Unit → SolanaM Unit}
    (h : ValidSerializedInput s ACC_MEM_LO specs ixLen) (hi : i < specs.length)
    (cont : Fresh s specs (accPtr ACC_MEM_LO specs i) → Same (Seen cpiPriv) (k ()) s) :
    Same (Seen cpiPriv)
      (AccountView.requireNonDup (accPtr ACC_MEM_LO specs i) >>= k) s := by
  refine quiet_bind (nondup (n := 0) _ _).quiet fun r t ok _ => ?_
  cases r
  obtain ⟨marker, rfl⟩ := (AccountView.requireNonDup_ok_iff ..).mp ok
  apply cont
  refine ⟨i, hi, ?_, rfl, marker⟩
  simp only [dupAt, List.getElem?_eq_getElem hi, Option.map_some, Option.getD_some]
  exact nonDup_of_marker_on_validInput h hi marker

theorem snapshot {a : Ptr} {k : UInt64 → SolanaM Unit}
    (cont : Same (Seen cpiPriv) (k (len s a)) s) :
    Same (Seen cpiPriv) (AccountView.dataLen a >>= k) s := by
  refine quiet_bind (loadU64_quiet _) fun x t ok _ => ?_
  cases ok
  exact cont

end Pilot.RouteProof
