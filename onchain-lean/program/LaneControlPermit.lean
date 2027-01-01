import LaneControlFront

namespace Program.LaneControlPermit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerExitLookup FirmLaneLookup FirmPermitIdentity
open MakerExitRequest (registrationSeeds)
open FirmWriteRule (registered records laneSeeds)
variable {s t u v : SvmState} {o a b c p d pid : Ptr}
  {owner reg cap book prod code : Raw} {e : FirmRule.Env}

def verify (o a b p d c pid : Ptr) : SolanaM Unit := do
  FirmPublish.registration o a pid
  LaneStartAccess.linked a p d
  FirmPublish.lane a b pid
  requireKeyEq (data b+78) (name c) 2001

theorem spec (who : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : MakerHeader.Image s b cap)
    (hp : MakerHeader.Image s p prod) (hd : MakerHeader.Image s d code)
    (hc : MakerHeader.Image s c book)
    (valid : records e reg cap = true) (room : 216 ≤ s.stackSp.toNat)
    (svc : FirmPermit.Service s o a b pid reg cap e) :
    Spec s (verify o a b p d c pid s) 216
      (registered e owner reg cap = true ∧ key reg 110 = prod.account.key ∧
        key reg 142 = code.account.key ∧ key cap 78 = book.account.key) := by
  obtain ⟨ra,ca⟩ := FirmPermit.sizes valid
  have one : Spec s (FirmPublish.registration o a pid s) 88
      (e.address (registrationSeeds reg) = some reg.account.key ∧ Linked owner reg 46 214) := by
    rw [regParts]
    have step := regLookup (pid := pid) ha.info.address (by omega)
    rw [svc.first] at step
    exact combine step (fun _ _ fr => asSpec (linked (owner := owner) (off := 46) (last := 214)
      (keyAfter who fr) (MakerHeader.later ha fr) (by rw [ra];decide)
      (by omega) (by rw [ra];decide)))
  have two (t : SvmState) (ok : FirmPublish.registration o a pid s = .ok () t)
      (fr : Frame s t 88) : Spec t (FirmPublish.lane a b pid t) 128
      (e.address (laneSeeds reg cap) = some cap.account.key ∧ Linked reg cap 10 190) := by
    rw [laneParts]
    have step := lookup (a := a) (pid := pid) (keyAfter hb.info.address fr)
      (by have := fr.level;omega)
    rw [svc.second t ok] at step
    exact combine step (fun _ _ r => asSpec (linked (owner := reg) (off := 10) (last := 190)
      (keyAfter ha.info.address (compose fr r)) (MakerHeader.later hb (compose fr r))
      (by rw [ca];decide) (by omega) (by rw [ca];decide)))
  have rest (t : SvmState) (ok : FirmPublish.registration o a pid s = .ok () t)
      (fr : Frame s t 88) : Spec t ((do
        LaneStartAccess.linked a p d
        FirmPublish.lane a b pid
        requireKeyEq (data b+78) (name c) 2001 : SolanaM Unit) t) 128
      ((key reg 110 = prod.account.key ∧ key reg 142 = code.account.key) ∧
        (e.address (laneSeeds reg cap) = some cap.account.key ∧ Linked reg cap 10 190) ∧
        key cap 78 = book.account.key) := by
    apply before (LaneStartBindings.linked (MakerHeader.later ha fr) ra
      (MakerHeader.later hp fr).info (MakerHeader.later hd fr).info)
    apply combine (two t ok fr) (b:=0)
    intro u _ frame
    have all := compose fr frame
    have left : AccountImage.KeyAt u (data b+78) (key cap 78) :=
      AccountImage.asKey (MakerHeader.later hb all).bytes 78 (by omega)
    have right := (MakerHeader.later hc all).info.address
    apply asSpec
    intro post
    simp only [requireKeyEq_ok_iff,AccountImage.keyEq left right.bytes.data]
  apply GovernCheck.change (combine one rest)
  simp only [registered,Linked,Bool.and_eq_true,beq_iff_eq]
  grind

end Program.LaneControlPermit
