import FirmPermitIdentity

namespace Program.FirmPermit
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitLookup FirmLaneLookup FirmPermitIdentity
open MakerExitRequest (registrationSeeds)
open FirmWriteRule (registered records laneSeeds)

abbrev identity (o a b pid : Ptr) : SolanaM Unit := do
  FirmPublish.registration o a pid
  FirmPublish.lane a b pid

structure Service (s : SvmState) (o a b pid : Ptr) (reg cap : Raw) (e : FirmRule.Env) : Prop where
  first : regResult s a pid = e.address (registrationSeeds reg)
  second : ∀ t, FirmPublish.registration o a pid s = .ok () t →
    result t a b pid = e.address (laneSeeds reg cap)

theorem sizes (ok : records e reg cap = true) :
    reg.data.length = 215 ∧ cap.data.length = 191 := by
  simp only [records,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.1.1.2,ok.2.1.2⟩

theorem spec (who : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : MakerHeader.Image s b cap)
    (valid : records e reg cap = true) (room : 216 ≤ s.stackSp.toNat)
    (svc : Service s o a b pid reg cap e) :
    Spec s (identity o a b pid s) 216 (registered e owner reg cap = true) := by
  obtain ⟨ra,ca⟩ := sizes valid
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
  apply GovernCheck.change (combine one two)
  simp only [registered,Linked,Bool.and_eq_true,beq_iff_eq,and_assoc]

theorem silent (o a b pid : Ptr) : BankTrace.Silent (identity o a b pid) :=
  BankTrace.bind (registration _ _ _) (fun _ => lane _ _ _)

end Program.FirmPermit
