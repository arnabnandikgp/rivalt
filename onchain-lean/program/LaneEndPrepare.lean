import LaneEndFront

namespace Program.LaneEndPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront (Context image slot writable rights prepare)
variable (ctx : Context s p len pid xs e)

def last (a m l q pid : Ptr) : SolanaM Unit := do
  LaneEndAccess.lane a l q pid
  LaneEndAccess.position m l q pid

def ownerSteps (o a m l q pid : Ptr) : SolanaM Unit := do
  LaneEndAccess.registration o a m pid
  MakerExit.margin o a m pid
  last a m l q pid

theorem parts (o b a m l q pid : Ptr) :
    LaneEndAccess.prepare o b a m l q pid = (do
      LaneEndFront.first o m l q
      LaneEndAccess.budget b l pid
      ownerSteps o a m l q pid : SolanaM Unit) := by
  simp only [LaneEndFront.first,GovernRole.assoc,ownerSteps,last]
  rfl

include ctx

theorem suffix (fr : Frame s t 304) (full : (record s p xs 2).data.length = 215) :
    Spec t (last (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) pid t) 248
      (LaneOK e (record s p xs 2) (record s p xs 4) (record s p xs 5) ∧
       PosOK e (record s p xs 3) (record s p xs 4) (record s p xs 5)) := by
  have reg := image ctx (i:=2) (by decide)
  have ma := image ctx (i:=3) (by decide)
  have ln := image ctx (i:=4) (by decide)
  have ps := image ctx (i:=5) (by decide)
  have room := ctx.room
  have level := fr.level
  have lane := LaneEndAuthority.laneSpec (reg:=record s p xs 2) (pos:=record s p xs 5)
    (e:=e) (keyAfter reg.info.address fr) (MakerHeader.later ln fr) (keyAfter ps.info.address fr)
    (keyAfter ctx.program fr) (writable ctx fr (by decide)) (by omega) (ctx.lane t fr full)
  unfold last
  refine combine (b:=120) lane ?_
  intro u ok frame
  have depth := frame.level
  have next := compose fr frame
  have size : (record s p xs 4).data.length = 191 := (lane.iff.mp ⟨u,ok⟩).1.2.2.1
  exact LaneEndAuthority.positionSpec (ma:=record s p xs 3) (e:=e) (keyAfter ma.info.address next)
    (MakerHeader.later ln next) (MakerHeader.later ps next) (keyAfter ctx.program next)
    (writable ctx next (by decide)) (by omega) size (ctx.position u next size)

theorem ownerSpec (fr : Frame s t 112) :
    Spec t (ownerSteps (accPtr p xs 0) (accPtr p xs 2) (accPtr p xs 3)
      (accPtr p xs 4) (accPtr p xs 5) pid t) 440
      (RegOK e (record s p xs 0) (record s p xs 2) (record s p xs 3) ∧
       MakerExitBound.MarginOK (env e) (record s p xs 0) (record s p xs 2) (record s p xs 3) ∧
       LaneOK e (record s p xs 2) (record s p xs 4) (record s p xs 5) ∧
       PosOK e (record s p xs 3) (record s p xs 4) (record s p xs 5)) := by
  have who := slot ctx (i:=0) (by decide)
  have reg := image ctx (i:=2) (by decide)
  have ma := image ctx (i:=3) (by decide)
  have room := ctx.room
  have level := fr.level
  have registered := LaneEndAuthority.regSpec (owner:=record s p xs 0) (ma:=record s p xs 3)
    (e:=e) (keyAfter who.info.address fr) (MakerHeader.later reg fr) (keyAfter ma.info.address fr)
    (keyAfter ctx.program fr) (by omega) (ctx.registration t fr)
  unfold ownerSteps
  refine combine (b:=352) registered ?_
  intro u ok frame
  have depth := frame.level
  have next := compose fr frame
  have full : (record s p xs 2).data.length = 215 := (registered.iff.mp ⟨u,ok⟩).1.2.1
  have margin := MakerExitBound.marginSpec (owner:=record s p xs 0) (e:=env e)
    (keyAfter who.info.address next) (MakerHeader.later reg next) (MakerHeader.later ma next)
    (keyAfter ctx.program next) (writable ctx next (by decide))
    (by omega) full (ctx.margin u next full)
  exact combine margin (fun _ _ f => suffix ctx (compose next f) full)

theorem spec : Spec s (prepare p pid xs s) 552 (rights s p xs e) := by
  rw [prepare,parts]
  have h := slot ctx (i:=1) (by decide)
  have room := ctx.room
  unfold rights Rights
  rw [← and_assoc]
  apply MakerBound.guarded (LaneEndFront.beginStep ctx)
  intro first
  have budget := LaneEndAuthority.budgetSpec (e:=e) (lane:=record s p xs 4)
    (image ctx (i:=1) (by decide)) ctx.program h.writable (by omega) (ctx.budget first.2)
  exact combine budget (fun _ _ fr => ownerSpec ctx fr)

end Program.LaneEndPrepare
