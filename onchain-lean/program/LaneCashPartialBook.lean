import LaneCashPartial

namespace Program.LaneCashPartialBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame keyAfter compose)
open BankTable (descriptor record)
open MakerExitBound (MarginOK)
open BankDescriptor (original)
open LaneCashPartial (Six imageAt writableAt)
variable {s t u z : SvmState} {p len pid reg ma pos lane : Ptr} {xs : List SerializedAccSpec}
    {i : Nat} {owner slot : Raw} {e : FirmRule.Env} {v w : SvmState}

variable (h : Six s p len pid xs e) (svc : LaneCashBookGuard.Services s p pid xs e)
include h svc

theorem budgetFrame (fr : Frame s t 528) (full : (record s p xs 4).data.length = 191)
    (ok : LaneCashGuard.budget (accPtr p xs 6) (accPtr p xs 4) pid t = .ok () u) :
    (descriptor xs 6).isDup = false ∧ Frame s u 640 := by
  have many := h.many
  have space := h.space
  have level := fr.level
  have op := ok
  rw [LaneCashBookGuard.parts,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨_,head,_⟩ := op
  have hi : 6 < xs.length := by omega
  have orig := original h.wire hi fr (FirmPermitHeader.marker head).1
  have slot := (BankSlot.setup h.wire.wire h.wire.low (BankTable.member hi) orig).1
  have im : MakerHeader.Image s (accPtr p xs 6) (record s p xs 6) :=
    ⟨slot.info,Nat.le_trans h.wire.low slot.high,slot.data,by
      rw [BankTable.size];exact UInt64.toNat_lt _⟩
  have spec := LaneCashBookGuard.budgetSpec (e:=e) (MakerHeader.later im fr)
    (keyAfter h.program fr) (by omega) (svc.budget t fr full)
  exact ⟨orig,compose fr (spec.frame u ok)⟩

theorem tailFrame (fr : Frame s t 408) (full : (record s p xs 4).data.length = 191)
    (ok : LaneCashBookGuard.tail (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5)
      (accPtr p xs 6) pid t = .ok () u) :
    (descriptor xs 6).isDup = false ∧ Frame s u 640 := by
  have room := h.space
  have depth := fr.level
  have ln := imageAt h fr (i:=4) (by decide)
  have ps := imageAt h fr (i:=5) (by decide)
  have root := imageAt h fr (i:=3) (by decide)
  have checked := LaneEndAuthority.positionSpec (ma:=record s p xs 3) (e:=e)
    root.info.address ln ps (keyAfter h.program fr) (writableAt h fr (by decide))
    (by omega) full (svc.position t fr full)
  simp only [LaneCashBookGuard.tail,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,live,w,pos,z,localOp,op⟩ := ok
  obtain ⟨_,rfl⟩ := (LaneCashLocalChecks.live ln.bytes full v).mp live
  have next := compose fr (checked.frame w pos)
  have size : (record s p xs 5).data.length = 157 := (checked.iff.mp ⟨w,pos⟩).1.2.2.1
  obtain ⟨_,rfl⟩ := (LaneCashLocalChecks.localOnly (imageAt h next (i:=5) (by decide)).bytes size z).mp localOp
  exact budgetFrame h svc next full op

theorem liveFrame (fr : Frame s t 280) (full : (record s p xs 2).data.length = 215)
    (root : MarginOK (LaneEndAuthority.env e) (record s p xs 0) (record s p xs 2) (record s p xs 3))
    (ok : LaneCashMakerGuard.live (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
      (accPtr p xs 5) (accPtr p xs 6) pid t = .ok () u) :
    (descriptor xs 6).isDup = false ∧ Frame s u 640 := by
  have space := h.space
  have level := fr.level
  have reg := imageAt h fr (i:=2) (by decide)
  have ma := imageAt h fr (i:=3) (by decide)
  have ln := imageAt h fr (i:=4) (by decide)
  have ps := imageAt h fr (i:=5) (by decide)
  have checked := LaneEndAuthority.laneSpec (reg:=record s p xs 2) (pos:=record s p xs 5)
    (e:=e) reg.info.address ln ps.info.address (keyAfter h.program fr)
    (writableAt h fr (by decide)) (by omega) (svc.lane t fr full)
  simp only [LaneCashMakerGuard.live,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,empty,w,lane,rest⟩ := ok
  obtain ⟨_,rfl⟩ := (LaneCashLocalChecks.root ma.bytes root.1.2.2.1 root.2.2.2.2.2.2.2 v).mp empty
  exact tailFrame h svc (compose fr (checked.frame w lane)) (checked.iff.mp ⟨w,lane⟩).1.2.2.1 rest

theorem makerFrame (fr : Frame s t 88)
    (ok : LaneCashMakerGuard.run (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) (accPtr p xs 6) pid t = .ok () u) :
    (descriptor xs 6).isDup = false ∧ Frame s u 640 := by
  have space := h.space
  have level := fr.level
  have who := imageAt h fr (i:=0) (by decide)
  have reg := imageAt h fr (i:=2) (by decide)
  have ma := imageAt h fr (i:=3) (by decide)
  have registered := LaneEndAuthority.regSpec (owner:=record s p xs 0) (ma:=record s p xs 3)
    (e:=e) who.info.address reg ma.info.address (keyAfter h.program fr) (by omega)
    (svc.registration t fr)
  simp only [LaneCashMakerGuard.run,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨v,op,w,⟨_,same⟩,z,marginOp,rest⟩ := ok
  subst w
  have delta := registered.frame v op
  have depth := delta.level
  have next := compose fr delta
  have full : (record s p xs 2).data.length = 215 := (registered.iff.mp ⟨v,op⟩).1.2.1
  have parent := MakerExitBound.marginSpec (owner:=record s p xs 0) (e:=LaneEndAuthority.env e)
    (keyAfter who.info.address delta) (imageAt h next (i:=2) (by decide)) (MakerHeader.later ma delta)
    (keyAfter h.program next) (writableAt h next (by decide)) (by omega) full (svc.margin v next full)
  exact liveFrame h svc (compose next (parent.frame z marginOp)) full
    (parent.iff.mp ⟨z,marginOp⟩) rest

end Program.LaneCashPartialBook
