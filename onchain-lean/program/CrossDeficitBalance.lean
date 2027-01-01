import CrossDeficitRead
import CancelKeeperAdd

namespace Program.CrossDeficitBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open WideOperation (Writes)
open CollectSequence (bind)
open CollectPending (packed)
variable {s t u : SvmState} {p a r n price : Ptr} {short : Bool}

open PlacementPreview (sound)
open PlacementArea (Space Frame)
open CrossDeficitRead (pos Images)
open CrossDeficitEligibility (Current)
variable {i : Nat} {ma : Ptr}

abbrev Balance (s : SvmState) (p : Ptr) (b : Bundle) (xs : List Item) :=
  CancelKeeperBalance.Balance s p (word b.ma.raw 83).toNat (xs.map (·.leg))

theorem first (room : Space p) (im : BytesAt s ma b.ma.raw.data)
    (wide : 162 ≤ b.ma.raw.data.length) :
    ∃ t, CancelKeeperTotals.start p (s.readU64 (ma+83)) s = .ok () t ∧ Frame s t p ∧
      Balance t p b [] := by
  rw [show s.readU64 (ma+83) = word b.ma.raw 83 from OwnerRead.wordAt im 83 (by omega)]
  exact CancelKeeperBalance.reset _ room _

theorem legs (ok : ∀ y ∈ xs, sound y.leg = true) :
    ∀ y ∈ xs.map (·.leg), sound y = true := by
  intro y member
  obtain ⟨z,hz,rfl⟩ := List.mem_map.mp member
  exact ok z hz

theorem next (h : Images s p ma r b x i) (valid : Current rt slot b rest i x)
    (low : s.stackSp.toNat ≤ p.toNat) (room : 48 ≤ s.stackSp.toNat)
    (prior : Balance s p b xs) (ok : ∀ y ∈ xs, sound y.leg = true) (len : xs.length < 16) :
    ∃ v t k flag, k ≤ 48 ∧ GovernInput.Frame s v k ∧ Frame v t p ∧
      CancelKeeperRow.add p (pos ma i) r false s = .ok flag t ∧ Balance t p b (xs++[x]) := by
  have data := CrossDeficitRead.reads h valid
  have space : Space p := by have := h.low;have := h.margin.fits;unfold Space;omega
  obtain ⟨u,k,small,fr,op⟩ := CancelKeeperAdd.checked data low room
  rw [ite_eq_left (PlacementPreview.soundIff.mp valid.valid).1] at op
  obtain ⟨updated,eq⟩ := data.advance low fr
  have good : ∀ y ∈ x.leg::xs.map (·.leg), sound y = true := by
    intro y hy
    rcases List.mem_cons.mp hy with rfl|other
    · exact valid.valid
    · exact legs ok y other
  obtain ⟨t,add,frame,out⟩ := CancelKeeperBalance.step space updated.input
    (CancelKeeperAdd.retained space low fr prior) good (by simp only [List.length_cons,List.length_map];omega)
  refine ⟨u,t,k,false || u.readU64 (pos ma i+4) != 0,small,fr,frame,?_,?_⟩
  · erw [CancelKeeperRow.add,bind (RouteRule.wordLoad ..),bind op,eq]
    exact (bind_ok_iff ..).mpr ⟨_,u,rfl,(bind_ok_iff ..).mpr
      ⟨_,u,rfl,(bind_ok_iff ..).mpr ⟨(),t,add,rfl⟩⟩⟩
  · rw [Balance,List.map_append]
    exact CancelKeeperAdd.reorder out

theorem deficit (h : Balance s (p+160) b xs)
    (ok : ∀ y ∈ xs, sound y.leg = true) (len : xs.length ≤ 16)
    (cash : (word b.ma.raw 83).toNat ≤ 10^15) :
    Wide.sign (p+208) s = .ok (decide (equity b xs < 0)) s := by
  have lim := (CancelHealth.many (legs ok)).2.2
  rw [List.length_map] at lim
  have bound : (equity b xs).natAbs < 2^127 := by
    unfold equity CancelHealth.equity Portfolio.unit
    omega
  have total : value s (p+208) = pack (equity b xs) := by
    rw [show p+208 = p+160+48 by rw [UInt64.add_assoc];rfl]
    exact h.net
  have sign : 2^127 ≤ value s (p+208) ↔ equity b xs < 0 := by
    rw [CollectBounds.negative,total,FundSigned.representable _ bound]
  rw [WideOperation.sign]
  simp only [sign]

end Program.CrossDeficitBalance
