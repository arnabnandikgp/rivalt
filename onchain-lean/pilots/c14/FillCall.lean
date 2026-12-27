import FillLocal

/-! Use the C10 response check with a request built in caller scratch.
The whole request is above the CPI buffer and below the stack cell. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2200000
namespace Pilot.FillProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs
open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy
open Pilot.QuoteGuard Pilot.Fill

theorem confirmStack [GuardCode] {s : SvmState} {accs : List AccountView} {book price producer leg : Ptr}
    {next : UInt64 → SolanaM Unit} (holds : Holds accs s)
    (bookIn : book ∈ accs) (priceIn : price ∈ accs) (producerIn : producer ∈ accs)
    (legLo : s.stackSp = leg) (legHi : leg.toNat + 176 ≤ stackCell.toNat)
    (room : AllocBound.frameTop callDepthCpi + 392 ≤ s.stackSp.toNat)
    (rest : ∀ x t, Holds accs t → t.stackSp = s.stackSp - 392 → Same (Seen cpiPriv) (next x) t) :
    Same (Seen cpiPriv) (Quotes.confirm book price producer leg >>= next) s := by
  rw [split_confirm]
  refine local_step holds (validate_local ..) fun _ v old stack => ?_
  refine quiet_bind (stackAlloc_quiet _) fun buf t alloc _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have ptr : buf = s.stackSp - 392 := by rw [hp, stack]; rfl
  have pos : buf.toNat + 392 = s.stackSp.toNat := by
    have le : (392 : UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr (by change 392 ≤ _; omega)
    rw [ptr, UInt64.toNat_sub_of_le _ _ le]
    change s.stackSp.toNat - 392 + 392 = _
    omega
  have top := holds.stack
  have bound : stackCell.toNat ≤ ACC_MEM_LO.toNat := by decide
  have current : Holds accs {v with stackSp := buf} :=
    old.of_same (fun _ _ => rfl) rfl (show buf.toNat ≤ stackCell.toNat by omega)
  have fits : (layout buf book price).Fits buf s.stackSp :=
    CpiBufLayout.Fits.of_metasFirst (Nat.le_refl _) (by change buf.toNat + 40 + 16 * 2 + 56 * 2 ≤ _; omega)
      (Nat.le_trans top (by decide)) (by change 2 ≤ 255; decide) (by change 2 ≤ 255; decide)
  have floor : AllocBound.frameTop callDepthCpi ≤ buf.toNat := Nat.le_of_add_le_add_right (pos.symm ▸ room)
  refine call_then (C := Seen cpiPriv) (fun _ _ h => h) (order := .metasFirst)
    (ix := ⟨leg, 142⟩) (next := fun rc => receive buf producer leg rc >>= next)
    current fits rfl top producerIn ?_ ?_ floor ?_ ?_ (SeedsKept.none _ _ 0) ?_
  · intro e h
    change e ∈ [(book, 0, 0), (price, 0, 0)] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    rcases h with rfl | rfl
    · exact bookIn
    · exact priceIn
  · intro a h
    change a ∈ [book, price] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    rcases h with rfl | rfl
    · exact bookIn
    · exact priceIn
  · change buf.toNat ≤ leg.toNat
    rw [legLo] at pos
    omega
  · change leg.toNat + 142 ≤ _
    omega
  · intro rc w hw sw _ _
    exact local_step hw (receive_local _ _ _ (by omega)) fun x t ht st => rest x t ht (st.trans (sw.trans ptr))


theorem quoteStep [GuardCode] {s : SvmState} {accs : List AccountView}
    {lots book price producer : Ptr} {next : Unit → SolanaM Unit} (holds : Holds accs s)
    (b : book ∈ accs) (p : price ∈ accs) (m : producer ∈ accs)
    (room : AllocBound.frameTop callDepthCpi + 568 ≤ s.stackSp.toNat)
    (rest : ∀ t, Holds accs t → s.stackSp.toNat ≤ t.stackSp.toNat + 568 → Same (Seen cpiPriv) (next ()) t) :
    Same (Seen cpiPriv) (quote lots book price producer >>= next) s := by
  unfold quote
  split
  · rw [pure_bind]
    exact rest _ holds (by omega)
  simp only [bind_assoc, pure_bind]
  refine quiet_bind (stackAlloc_quiet _) fun leg t alloc _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have pos : leg.toNat + 176 = s.stackSp.toNat := by
    have le : (176 : UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr (by change 176 ≤ _; omega)
    have eq : leg = s.stackSp - 176 := hp
    rw [eq, UInt64.toNat_sub_of_le _ _ le]
    change s.stackSp.toNat - 176 + 176 = _
    omega
  have top := holds.stack
  have current : Holds accs {s with stackSp := leg} :=
    holds.of_same (fun _ _ => rfl) rfl (show leg.toNat ≤ stackCell.toNat by omega)
  refine local_step current (requestLocal _ _ _ (by omega)) fun _ w h eq => ?_
  change w.stackSp = leg at eq
  refine confirmStack h b p m eq (by omega) (by rw [eq]; omega) fun _ u old sp => ?_
  apply rest u old
  have le : (392 : UInt64) ≤ leg := UInt64.le_iff_toNat_le.mpr (by change 392 ≤ _; omega)
  rw [sp, eq, UInt64.toNat_sub_of_le _ _ le]
  change _ ≤ leg.toNat - 392 + 568
  omega

end Pilot.FillProof
