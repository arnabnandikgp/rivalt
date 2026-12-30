import BankReleaseResults

namespace Program.BankReleaseReadback
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseWitness
open BankReleaseSigned (Service Receipt)
open Portfolio (due)
open scoped Classical
variable {left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut raw : Raw}

open BankReleasePreserved (retained writes)
open BankReleaseSnapshot (request)
open BankReleaseStore (Fits)

theorem cashSize {n : Nat} (sz : raw.data.length = 76)
    (paid : Venue.Release.credit raw n = some cashOut) : Fits raw cashOut := by
  unfold Venue.Release.credit at paid
  split at paid
  · cases paid
    exact ⟨rfl,rfl⟩
  · simp only [Option.bind_eq_bind,Option.bind_eq_some_iff,Option.pure_def] at paid
    obtain ⟨_,_,k,_,eq⟩ := paid
    cases eq
    have a := (overwrite raw.data (encode 8 (Wire.read raw.data 44 8-n)) 44
      (by rw [Wire.width,sz];decide)).1
    have b := (overwrite (put raw.data 44 (encode 8 (Wire.read raw.data 44 8-n)))
      (encode 8 (Wire.read raw.data 60 8+n)) 60 (by rw [Wire.width,a,sz];decide)).1
    exact ⟨(length64 _ 68 k (by rw [b,a,sz];decide)).trans (b.trans a),rfl⟩

theorem recSize (sz : raw.data.length = 124) (loc : Bytes) (len : loc.length = 27) (seq : Ptr) :
    (ReleaseRevision.record raw loc seq).data.length = 124 := by
  have prior := (overwrite raw.data loc 81 (by omega)).1
  exact (length64 _ 108 seq (by rw [prior,sz];decide)).trans (prior.trans sz)

theorem posSize (sz : raw.data.length = 157) (v : Portfolio.Row) (left : Ptr) :
    (ReleaseFlowResult.position raw v left).data.length = 157 := by
  have first := length64 raw.data 45 left (by omega)
  exact (overwrite _ (CollectCopy.body v) 81
    (by simp [CollectCopy.body,Cross.enc,Wire.width,first,sz])).1.trans (first.trans sz)


variable (h : Service s p xs len e keys addr)
    (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut)
include h eff

theorem front :
    let a := rows s p xs
    headRows (rows post p xs) = [a.owner,a.domain,ReleasePayStore.parent a.margin right rev,
      ReleaseFlowResult.position a.pos v left,a.risk,ReleaseRevision.record a.exec change.location seq,cashOut] := by
  intro a
  have ready := eff.admitted.1
  have sh := ready.2.2.2.1
  have lo := ready.1.1
  have im := BankReleaseTable.images h.wire h.id lo sh (h.passive sh)
  have fixed (j : Nat) (low : j < 7) (skip : j ≠ 2 ∧ j ≠ 3 ∧ j ≠ 5 ∧ j ≠ 6) :
      BankTable.record post p xs j = BankTable.record s p xs j :=
    (retained h eff).sameRecord _ (by omega) (by unfold writes;omega)
  have m := BankCashImage.updated (s := s) (i := 2) eff.parent
    ((ReleasePayStore.lengths im.ms im.ps left right rev).1.trans sh.margin.width.symm)
  have ip := BankCashImage.updated (s := s) (i := 3) eff.position
    ((posSize im.ps v left).trans sh.position.width.symm)
  have r := BankCashImage.updated (s := s) (i := 5) eff.record
    ((recSize im.es _ (BankReleaseOrder.ordering eff).2 seq).trans sh.record.width.symm)
  have fits := cashSize im.ls eff.decision.2.2.2.2.1
  have l := BankCashImage.updated (s := s) (i := 6) eff.ledger (fits.1.trans BankTable.size)
  have led : BankTable.record post p xs 6 = cashOut := l.trans fits.2
  simp only [headRows,BankReleaseTable.rows,led,m,ip,r,fixed 0 (by decide) (by decide),fixed 1 (by decide) (by decide),
    fixed 4 (by decide) (by decide)]
  rfl

theorem readback :
    records post p xs = (ReleaseRequest.result (request s p xs e addr v)
      (BankReleaseRun.units s p xs len) left right change out seq rev cashOut).1 := by
  rw [BankReleaseWitness.full eff.admitted.1.1.1,front h eff,BankReleaseResults.tailRead h eff]
  rfl

end Program.BankReleaseReadback
