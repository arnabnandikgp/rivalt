import CohortCloseEventDetail

namespace Program.CohortCloseEventArrival
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FundBuffer (Source Prefix)
open Governance (field)
open CollectSequence (bind)
variable {s t u : SvmState} {ex p q : Ptr} {e : OrderRule.Row} {xs : Bytes}
open CohortCloseEventInput

open CohortCloseEventDetail (later zero)
variable {body : Bytes} {i : Nat}

theorem splice (src : Contribution s q xs) (record : Source s ex e.raw.data)
    (width : 116 ≤ e.raw.data.length) (room : i ≤ 162)
    (h : Prefix 256 s t p body i) (on : present xs = true) :
    ∃ u, (do
      memcpy (p+16+UInt64.ofNat i) q 19
      storeU64 (p+16+UInt64.ofNat i) 19 (← loadU64 ex 100)
      memcpy (p+16+UInt64.ofNat i+27) (q+27) 48) t = .ok () u ∧
      Prefix 256 s u p (body++arrival e xs) (i+75) := by
  have cap := src.room
  rw [size,ite_eq_left on] at cap
  obtain ⟨_,o1,c⟩ := h.field src.data 0 19 (by omega) (by omega)
  obtain ⟨_,o2,d⟩ := c.word record 100 (by omega) (by omega)
  obtain ⟨u,o3,out⟩ := d.field src.data 27 48 (by omega) (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at o1
  refine ⟨u,?_,?_⟩
  · refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    rw [bind (RouteRule.wordLoad ..)] at o2 ⊢
    unfold storeU64 at o2 ⊢
    rw [UInt64.ofNat_add,← UInt64.add_assoc] at o2
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    rw [show i+19+8 = i+27 by omega,UInt64.ofNat_add,← UInt64.add_assoc] at o3
    exact o3
  · rw [arrival,ite_eq_left on]
    simp only [List.drop_zero,List.append_assoc,Nat.add_assoc] at out ⊢
    exact out

theorem current (src : Contribution s q xs) (record : Source s ex e.raw.data)
    (width : 116 ≤ e.raw.data.length) (room : i ≤ 162)
    (h : Prefix 256 s t p body i) :
    ∃ u, CohortCloseEmit.arrival (p+16+UInt64.ofNat i) q ex t = .ok () u ∧
      Prefix 256 s u p (body++arrival e xs) (i+size xs) := by
  simp only [CohortCloseEmit.arrival,bind (RouteRule.byteLoad t q 0),later src h]
  by_cases on : present xs = true
  · simp only [on,ite_true,size]
    exact splice src record width room h on
  · simp only [ite_eq_right on,arrival,size]
    exact zero h room

end Program.CohortCloseEventArrival
