import PlacementAliasVisit

namespace Program.PlacementAliasPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

open PlacementChosen (cursor)
open PlacementBankWitness (index)
open PlacementTickPass (position)
open PlacementPositionRule (address)
open PlacementPositionRoute (start request page)
open PlacementPackedDecision (scratch)
open PlacementBranchStart (buffer)
open PlacementBankOrder (branch)
open PlacementContext (base state)
open BankTable (descriptor record)
open CollectTable (input)
variable {ip : Raw} {b : UInt8} {ctx : Ptr} {a y : SvmState} {m n : Nat}

open PlacementAliasSlot (Passive Selected)
open PlacementContext (Pointers)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementRequestRoute (prepare check post)
variable {rt : StartRule.Runtime} {prior : Ptr}

open PlacementAliasPage (Window Enter)
open PlacementMemberKeep (Local)
variable {r dst acc : Ptr} {raw : Raw}

open PlacementAliasWindow (localStep advance pick)
variable {pagePtr cell : Ptr}

open PlacementMemberDecision (kind)
open LaneCashLeg (spent)
open PlacementTickPass (tick)
variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
    (sel : Selected s p xs i ip)
include h ready pass sel

theorem before (win : Window s t p len xs ctx m) (space : 336 ≤ t.stackSp.toNat)
    (valid : Portfolio.validLeg (Venue.Release.leg ip) = true)
    (op : tick p len xs i ctx t = .ok () u) :
    ∃ n, n ≤ m+336 ∧ Window s u p len xs ctx n := by
  have fixed := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have high := win.hi
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have hi : ctx.toNat+424 ≤ 0x400000000 := by omega
  have src : PlacementMemberSource.Source t ctx (position p xs i) ip :=
    ⟨(PlacementAliasSlot.image h.bank sel win.frame).bytes,sel.width,valid,by omega,
      win.lo,Nat.le_trans hi sel.im.above⟩
  have fits := fixed.exec.bytes.fits
  have endRec : (dataPtr (slots p xs len).exec).toNat+124 ≤ 2^64 := by
    rw [fixed.execSize] at fits
    exact fits
  obtain ⟨_,v,_,built,step⟩ := (PlacementMemberDecision.decision src
    (Nat.le_trans high fixed.exec.above) endRec).mp op
  have later := localStep win (PlacementBefore.frame built hi)
  by_cases live : kind ip = 1
  · rw [ite_eq_left live] at step
    rw [PlacementBefore.cost,ite_eq_left live] at later
    have x := win.frame.level
    have y := later.frame.level
    have visited := PlacementAliasVisit.passed h ready pass later (by omega) step
    exact ⟨_,by omega,visited⟩
  · rw [ite_eq_right live] at step
    cases step
    rw [PlacementBefore.cost,ite_eq_right live] at later
    exact ⟨_,by omega,later⟩

theorem prepared (win : Window s t p len xs ctx m) (space : 384 ≤ t.stackSp.toNat)
    (op : prepare p len xs i ctx t = .ok () u) :
    ∃ n, n ≤ m+384 ∧ Window s u p len xs ctx n := by
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  unfold prepare at op
  rw [PlacementTickEntry.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨v,head,rest⟩ := op
  obtain ⟨_,eq⟩ := (PlacementTickEntry.layoutCheck
    (after im.exec win.frame).bytes im.execSize
    (after im.layout win.frame).bytes im.layoutSize).mp head
  subst v
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨w,leg,run⟩ := rest
  have pos := PlacementAliasSlot.image h.bank sel win.frame
  have spec := PlacementTickEntry.leg pos.bytes sel.width (by omega) pos.above
  have afterLeg := advance win (spec.frame w leg)
  have level := afterLeg.frame.level
  have init := win.frame.level
  have cost : spent t (dataPtr (cursor p xs i)) ≤ 48 := by
    unfold spent CollectPosition.used
    split <;> decide
  obtain ⟨n,bound,last⟩ := before h ready pass sel afterLeg (by omega)
    (spec.iff.mp ⟨w,leg⟩) run
  exact ⟨n,by omega,last⟩

end Program.PlacementAliasPrepare
