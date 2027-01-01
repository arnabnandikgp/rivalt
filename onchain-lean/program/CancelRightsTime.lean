import CancelRights
import PackedBytes
import RouteRule

namespace Program.CancelRightsTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open CollectSequence (bind)
variable {s : SvmState} {p slot now i : Ptr} {row : Raw} {j n : Nat} {time : Int}

/-- Both deadlines precede the variable number of candidates.
The start of the selected row is offset zero for an individual order. -/
def due (row : Raw) (j n : Nat) (time : Int) : Bool :=
  decide (read row.data (j+181) 8 ≤ n ∨ RiskWire.signed row.data (j+189) 8 ≤ time)

theorem future :
    due row j n time = false ↔
      n < read row.data (j+181) 8 ∧ time < RiskWire.signed row.data (j+189) 8 := by
  simp [due]

theorem boundary (eq : n = read row.data (j+181) 8 ∨ time = RiskWire.signed row.data (j+189) 8) :
    due row j n time = true := by
  rw [due,decide_eq_true_eq]
  exact eq.imp (fun h => Nat.le_of_eq h.symm) (fun h => Int.le_of_eq h.symm)

theorem readRow (im : BytesAt s p row.data) (room : j+197 ≤ row.data.length) :
    CancelRights.expired (atOffset p j) slot now s =
      .ok (due row j slot.toNat now.toBitVec.toInt) s := by
  have endSlot : (s.readU64 (atOffset p j+181)).toNat = read row.data (j+181) 8 := by
    rw [PackedBytes.add]
    exact read64 im (j+181) (by omega)
  have endTime : (s.readU64 (atOffset p j+189)).toBitVec.toInt =
      RiskWire.signed row.data (j+189) 8 := by
    rw [PackedBytes.add]
    exact OwnerDelegate.signedRead (read64 im (j+189) room)
  rw [CancelRights.expired,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  simp only [Pure.pure,SolanaM.pure,SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  simp only [Bool.or_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,endSlot,
    Bool.not_eq_true',Bool.eq_false_iff,ne_eq,FundFresh.less,endTime,Int.not_lt,due]

theorem individual (im : BytesAt s p row.data) (len : row.data.length = 390) :
    CancelRights.expired p slot now s = .ok (due row 0 slot.toNat now.toBitVec.toInt) s := by
  simpa only [atOffset,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] using
    readRow (slot := slot) (now := now) (j := 0) im (by omega)

theorem packed (im : BytesAt s p row.data) (len : row.data.length = 6349) (small : i.toNat < 16) :
    CancelRights.expired (p+109+i*390) slot now s =
      .ok (due row (PackedRule.offset i.toNat) slot.toNat now.toBitVec.toInt) s := by
  rw [PackedBytes.base]
  exact readRow im (by unfold PackedRule.offset;omega)

end Program.CancelRightsTime
