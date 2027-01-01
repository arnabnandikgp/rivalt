import CohortCloseFinishCounters

namespace Program.CohortCloseFinishPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FlatDefaultChain (Chain init)
open CollectSequence (bind)
open FlatDefaultRule (advances)
variable {s u v : SvmState} {ma ip ex prior x : Ptr} {a pos : Bytes}
open CohortCloseFinishStep

open CohortCloseFinishCounters (inc)

def turns (prior x : Ptr) :=
  prior != 0 && (x == 0 || PlacementDraft.short prior != PlacementDraft.short x)

def touch (ip : Ptr) (change : Bool) : SolanaM Unit := do
  if change then Owner.bump ip (UInt64.ofNat 129)

def result (pos : Bytes) (change : Bool) := if change then inc pos 129 else pos

theorem split :
    CohortCloseReceiver.finish ma ip ex prior s =
      (touch ip (turns prior (s.readU64 (ip+57))) >>= fun _ =>
        CohortCloseFinishCounters.commit ma ex) s := by
  rw [CohortCloseReceiver.finish,bind (RouteRule.wordLoad ..)]
  unfold touch turns
  split <;> rfl

theorem changed {change : Bool} (im : BytesAt s ip pos) (wide : 137 ≤ pos.length)
    (ok : change = false ∨ Room pos 129) :
    ∃ u, touch ip change s = .ok () u ∧
      Chain s u ip pos (result pos change) (if change then 137 else 0) := by
  cases change
  · exact ⟨s,rfl,init im⟩
  · exact checked (init im) wide (by decide) (ok.resolve_left (by decide))

theorem failed {change : Bool} (im : BytesAt s ip pos) (wide : 137 ≤ pos.length)
    (bad : ¬(change = false ∨ Room pos 129)) :
    touch ip change s = .err 6010 s := by
  cases change
  · exact False.elim (bad (.inl rfl))
  · exact denied (init im) wide (by decide) (fun ok => bad (.inr ok))

/-- Counter generation advances exactly on closing or crossing a live
position. The comparison includes the two's-complement lower endpoint. -/
theorem direction (prior x : Ptr) : turns prior x =
    (prior.toBitVec.toInt != 0 && prior.toBitVec.toInt.sign != x.toBitVec.toInt.sign) := by
  apply Bool.eq_iff_iff.mpr
  have side (v : Ptr) : PlacementDraft.short v = true ↔ v.toBitVec.toInt < 0 := by
    simp only [PlacementDraft.short,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
      BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,
      show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
    have := v.toNat_lt
    split <;> omega
  have flat (v : Ptr) : v = 0 ↔ v.toBitVec.toInt = 0 := by
    rw [←UInt64.toNat_inj,UInt64.toNat_zero,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
    have := v.toNat_lt
    split <;> omega
  have eq : PlacementDraft.short prior = PlacementDraft.short x ↔
      (prior.toBitVec.toInt < 0 ↔ x.toBitVec.toInt < 0) := by rw [Bool.eq_iff_iff,side,side]
  simp only [turns,Bool.and_eq_true,Bool.or_eq_true,bne_iff_ne,ne_eq,beq_iff_eq,eq,flat]
  generalize prior.toBitVec.toInt = a
  generalize x.toBitVec.toInt = b
  have sg (v : Int) : v.sign = (if v < 0 then -1 else if v = 0 then 0 else 1) := by
    split
    · exact Int.sign_eq_neg_one_of_neg (by assumption)
    · split
      · next h => rw [h];rfl
      · exact Int.sign_eq_one_of_pos (by omega)
  rw [sg a,sg b]
  repeat' first | split | omega

end Program.CohortCloseFinishPosition
