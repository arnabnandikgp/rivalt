import CohortCloseDrawJournal

namespace Program.CohortCloseDrawWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open CohortCloseSettlement (budget gross journal)
open AccountView (dataPtr)
open FlatDefaultRule (advance epoch funded cap)
open LaneEndSigns (wordNat)
open SweepFeesMath (minus)
open SweepFeesEligible (load)
open CollectSequence (bind)
open FlatDefaultChain (Chain init)
open CohortCloseFinishStep (retain)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {p g : Ptr} {rt : StartRule.Runtime} {a d : Bytes} {i z : Nat}
open CohortCloseDrawInput (Input Space amount fits)
open CohortCloseDrawRoom (room unchanged)
open CohortCloseDrawCall (Moved)

def debit (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  put (put b.i.raw.data 76 (encode 8 (funded b.cash-k.draw))) 84 (advance b.i 84)

theorem debited (im : BytesAt s p b.i.raw.data) (wi : 92 ≤ b.i.raw.data.length)
    (sz : k.draw ≤ cap) (ok : budget b k) (pass : room b k) :
    ∃ t, FlatDefaultAdjust.debit p (amount k) s = .ok () t ∧
      Chain s t p b.i.raw.data (debit b k) 92 := by
  have read : s.readU64 (p+76) = word b.i.raw 76 := OwnerRead.wordAt im 76 (by omega)
  have val : (word b.i.raw 76 - amount k).toNat = funded b.cash - k.draw := by
    rw [minus (by rw [fits sz,wordNat];exact ok.1),fits sz,wordNat]
    rfl
  obtain ⟨u,a,h⟩ := (FlatDefaultChain.init im).word 76 _ _ val (by omega)
  obtain ⟨t,c,last⟩ := h.bump 84 wi pass.1
  refine ⟨t,?_,last⟩
  rw [FlatDefaultAdjust.debit,load,read,show (76:Ptr) = UInt64.ofNat 76 by rfl,bind a]
  exact c

def post (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) (g : Ptr) : SolanaM Unit := do
  FlatDefault.charge (dataPtr q.j) (← loadU64 (dataPtr q.risk) 197) g (← loadU64 (dataPtr q.j) 132)
  FlatDefault.totals (dataPtr q.j) (amount k) 0 0 0
  FlatDefaultAdjust.debit (dataPtr q.i) (amount k)

abbrev Steps (s t : SvmState) (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle)
    (k : CohortClosePlan.Quote) :=
  ∃ u, Chain s u (dataPtr q.j) b.j.raw.data (journal b k) 204 ∧
    Chain u t (dataPtr q.i) b.i.raw.data (debit b k) 92

theorem written (im : Input s q b) (hd : header rt b) (sp : Space q b)
    (sz : k.draw ≤ cap) (ok : budget b k) (mv : Moved s t q b k) (pass : room b k) :
    ∃ v, post q k (UInt64.ofNat (gross b k)) t = .ok () v ∧ Steps t v q b k := by
  have wj : 204 ≤ b.j.raw.data.length := (width hd).j
  have wr : 243 ≤ b.risk.raw.data.length := (width hd).risk
  have jm := unchanged im.j sp.j mv.1
  have rm := unchanged im.risk sp.risk mv.1
  have epoch : t.readU64 (dataPtr q.risk+197) = word b.risk.raw 197 := OwnerRead.wordAt rm 197 (by omega)
  have r : t.readU64 (dataPtr q.j+132) = word b.j.raw 132 := OwnerRead.wordAt jm 132 (by omega)
  obtain ⟨u,a,first⟩ := CohortCloseDrawJournal.charge jm wj ok
  obtain ⟨v,c,next⟩ := CohortCloseDrawJournal.total first wj sz pass
  have afterJ := retain next (unchanged im.i sp.i mv.1) sp.sep
  obtain ⟨z,d,last⟩ := debited afterJ (width hd).i sz ok pass
  refine ⟨z,?_,v,next,last⟩
  rw [post,load,load,epoch,r,bind a,bind c]
  exact d

end Program.CohortCloseDrawWrite
