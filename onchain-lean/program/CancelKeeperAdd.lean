import CancelKeeperReads

namespace Program.CancelKeeperAdd
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (sound)
open CollectContribution (gross price)
variable {x : Row} {xs : List Row} {cash : Nat}

open PlacementArea (Space Frame Layout)
open WideMemory (value)
open WideDivide (pack)
open CollectSequence (bind)
open CancelHealth (equity exposed weight weights claim breach)
variable {s t : SvmState} {p a slot n m r : Ptr} {short : Bool}
open CancelKeeperBalance (Balance Input)
open CancelKeeperTotals (finish)

open PlacementExposure (Reads)
open CollectLeg (leg)
variable {v : SvmState} {ma risk : Raw} {i : Nat}

open CancelKeeperReads (Data)
open CollectSequence (refused)
open CancelKeeperBalance (step)
variable {seen : Bool}

theorem retained {used : Nat} (h : Space p) (low : s.stackSp.toNat ≤ p.toNat)
    (fr : GovernInput.Frame s t used) (b : Balance s p cash xs) :
    Balance t p cash xs := by
  have hi := h.pos 3 (by decide)
  refine ⟨?_,?_⟩
  · exact (WideMemory.unchanged (s:=s) (t:=t) (h.fit 0)
      (fun j ge _ => fr.keep j (Nat.le_trans low ge))).trans b.weighted
  · exact (WideMemory.unchanged (s:=s) (t:=t) (h.fit 3)
      (fun j ge _ => fr.keep j (by omega))).trans b.net

theorem reorder (b : Balance s p cash (x::xs)) : Balance s p cash (xs ++ [x]) := by
  constructor
  · rw [b.weighted];simp [weights,Nat.add_comm]
  · rw [b.net];simp [equity,Int.add_comm]

theorem triggered : exposed (xs ++ [x]) = (exposed xs || x.leg.q != 0) := by
  simp [exposed]

variable (d : Data s p slot a x) (low : s.stackSp.toNat ≤ p.toNat)
    (space : 48 ≤ s.stackSp.toNat)
include d low space

theorem checked :
    let q := s.readU64 (slot+4)
    ∃ v k, k ≤ 48 ∧ GovernInput.Frame s v k ∧
      CancelKeeperRow.position slot (PlacementPortfolio.size q) (decide (q ≥ 0x8000000000000000)) s =
        if Portfolio.validLeg x.leg then .ok () v else .err 6010 v := by
  intro q
  have high := d.view.area.slotLo
  have sp : CollectMagnitudes.Space s slot := ⟨space,by omega,d.view.area.slotHi⟩
  have size := d.input.size
  have sign := d.input.sign
  rw [← d.view.fields.leg] at size sign ⊢
  exact CancelKeeperChecked.exactCode sp size sign

theorem rejected (bad : Portfolio.validLeg x.leg = false) :
    ∃ t k, k ≤ 48 ∧ GovernInput.Frame s t k ∧
      CancelKeeperRow.add p slot a seen s = .err 6010 t := by
  obtain ⟨u,k,small,fr,op⟩ := checked d low space
  rw [bad,ite_eq_right (by decide)] at op
  refine ⟨u,k,small,fr,?_⟩
  erw [CancelKeeperRow.add,bind (RouteRule.wordLoad ..),refused op]

theorem passed (h : Space p) (b : Balance s p cash xs)
    (ok : ∀ y ∈ x::xs, sound y = true) (len : (x::xs).length ≤ 16) :
    ∃ v t k, k ≤ 48 ∧ GovernInput.Frame s v k ∧ Frame v t p ∧
      CancelKeeperRow.add p slot a (exposed xs) s = .ok (exposed (xs ++ [x])) t ∧
      Balance t p cash (xs ++ [x]) := by
  obtain ⟨u,k,small,fr,op⟩ := checked d low space
  have good := (PlacementPreview.soundIff.mp (ok x (by simp))).1
  rw [ite_eq_left good] at op
  obtain ⟨next,same⟩ := d.advance low fr
  obtain ⟨t,add,frame,out⟩ := step h next.input (retained h low fr b) ok len
  refine ⟨u,t,k,small,fr,frame,?_,reorder out⟩
  erw [CancelKeeperRow.add,bind (RouteRule.wordLoad ..),bind op,same,triggered,← next.seen]
  exact (bind_ok_iff ..).mpr ⟨_,u,rfl,(bind_ok_iff ..).mpr
    ⟨_,u,rfl,(bind_ok_iff ..).mpr ⟨(),t,add,rfl⟩⟩⟩

end Program.CancelKeeperAdd
