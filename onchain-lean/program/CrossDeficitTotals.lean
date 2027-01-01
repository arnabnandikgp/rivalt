import CrossDeficitEventSource
import AdlPermitNet
import CollectAmounts

namespace Program.CrossDeficitTotals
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

open WideMemory (Fits Apart value)
open CrossDeficitPlan (Track enc128)
open AdlPermitNet (Frame saved)
open WideDivide (pack)
open CollectSequence (bind)
variable {s : SvmState} {p : Ptr} {a : Track}

structure Totals (s : SvmState) (p : Ptr) (b : Bundle) (xs : List Item) (a : Track) : Prop where
  space : p.toNat+256 ≤ 2^64
  above : s.stackSp.toNat ≤ p.toNat
  equity : value s (p+208) = pack (CrossDeficitRule.equity b xs)
  weight : value s (p+160) = pack (CancelHealth.weights (xs.map (·.leg)) : Int)
  adjustment : value s (p+96) = pack a.withheld

theorem result (h : Totals s p b xs a)
    (valid : ∀ x ∈ xs, PlacementPreview.sound x.leg = true) :
    ∃ t, CrossDeficit.totals p s = .ok () t ∧ Frame s t (p+112) ∧
      FundBuffer.Source t (p+112) (enc128 (surplus b xs)) ∧
      FundBuffer.Source t (p+128) (enc128 (surplus b xs-a.withheld*10000)) := by
  have space := h.space
  have top := h.above
  have addr (i : Nat) (lt : i ≤ 208) :
      (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have h1 : (p+96).toNat = p.toNat+96 := addr 96 (by decide)
  have h2 : (p+112).toNat = p.toNat+112 := addr 112 (by decide)
  have h3 : (p+128).toNat = p.toNat+128 := addr 128 (by decide)
  have h4 : (p+160).toNat = p.toNat+160 := addr 160 (by decide)
  have one : Fits (p+96) := by unfold Fits;omega
  have two : Fits (p+112) := by unfold Fits;omega
  have three : Fits (p+128) := by unfold Fits;omega
  have four : Fits (p+160) := by unfold Fits;omega
  have bound : ∀ x ∈ xs.map (·.leg), PlacementPreview.sound x = true := by
    intro y hy
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp hy
    exact valid x hx
  have exactWeight := (CancelHealth.many bound).2.1
  rw [Portfolio.quantum,List.map_map] at exactWeight
  change _ = (xs.map (fun x => CancelHealth.maintenance x.leg)).sum at exactWeight
  obtain ⟨u,o1,c1⟩ := WideOperation.times s two (p+208) 10000
  rw [h.equity,FundSigned.product] at c1
  obtain ⟨v,o2,c2⟩ := WideOperation.times u three (p+160) 1000000
  rw [c1.other four (.inl (by omega)),h.weight,FundSigned.product] at c2
  obtain ⟨w,o3,c3⟩ := WideOperation.sub v two (p+112) (p+128)
  rw [c2.other two (.inr (by omega)),c1.eq,c2.eq,CollectAmounts.difference] at c3
  have normal : value w (p+112) = pack (surplus b xs) := by
    rw [surplus,← exactWeight,c3.eq]
    rfl
  obtain ⟨y,o4,c4⟩ := WideOperation.times w three (p+96) 10000
  rw [c3.other one (.inr (by omega)),c2.other one (.inr (by omega)),
    c1.other one (.inr (by omega)),h.adjustment,FundSigned.product] at c4
  obtain ⟨t,o5,c5⟩ := WideOperation.sub y three (p+112) (p+128)
  rw [c4.other two (.inr (by omega)),normal,c4.eq,CollectAmounts.difference] at c5
  have fr : Frame s t (p+112) :=
    (((((saved c1 (by omega) (by omega)).thenDo (saved c2 (by omega) (by omega))).thenDo
      (saved c3 (by omega) (by omega))).thenDo (saved c4 (by omega) (by omega))).thenDo
      (saved c5 (by omega) (by omega)))
  have norm := WideMemory.bytes t (p+112) two
  have cons := WideMemory.bytes t (p+128) three
  rw [c5.other two (.inr (by omega)),c4.other two (.inr (by omega)),normal] at norm
  rw [c5.eq] at cons
  refine ⟨t,?_,fr,⟨norm,by rw [fr.level];omega⟩,⟨cons,by rw [fr.level];omega⟩⟩
  rw [CrossDeficit.totals,bind o1,bind o2,bind o3,bind o4]
  exact o5

end Program.CrossDeficitTotals
