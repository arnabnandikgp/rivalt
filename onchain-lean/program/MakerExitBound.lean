import MakerExitIdentity

namespace Program.MakerExitBound
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitHeader MakerExitIdentity MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds)

def RegOK (e : MakerExitRequest.Env) (owner reg m : Raw) :=
  Valid reg e.clearing 215 0x420dd5c7976ac4e7 ∧
    e.address (registrationSeeds reg) = some reg.account.key ∧ Registration owner reg m

def MarginOK (e : MakerExitRequest.Env) (owner reg m : Raw) :=
  Valid m e.clearing 1698 0x30a1c450c38e1198 ∧
    e.address (marginSeeds owner reg m) = some m.account.key ∧ Margin owner reg m

theorem equivalent :
    MakerExitRequest.authorized e owner reg m = true ↔
      owner.signer = true ∧ RegOK e owner reg m ∧ MarginOK e owner reg m := by
  have tag : encode 8 (0x420dd5c7976ac4e7 : Ptr).toNat = MakerExitRule.tag := by rfl
  have ma : encode 8 (0x30a1c450c38e1198 : Ptr).toNat = MakerExitRequest.marginTag := by rfl
  simp only [MakerExitRequest.authorized,MakerExitRequest.bound,RegOK,MarginOK,Valid,
    Registration,Margin,tag,ma,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    show (215 : Ptr).toNat = 215 by rfl,show (1698 : Ptr).toNat = 1698 by rfl]
  grind

theorem regSpec (ho : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : Address.Stored s (name b) m.account.key)
    (prog : Address.Stored s pid e.clearing)
    (w : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ reg.account.writable = true)
    (room : 88 ≤ s.stackSp.toNat)
    (svc : reg.data.length = 215 → regResult s a pid = e.address (registrationSeeds reg)) :
    Spec s (MakerExit.registration o a b pid s) 88 (RegOK e owner reg m) := by
  rw [regParts]
  apply MakerBound.guarded (header ha prog w (by decide))
  intro good
  have size : reg.data.length = 215 := good.2.2.1
  have result := regLookup (pid := pid) ha.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (registration
    (owner := owner) (m := m) (keyAfter ho fr) (MakerHeader.later ha fr) (keyAfter hb fr) size))

theorem marginSpec (ho : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hb : MakerHeader.Image s b m)
    (prog : Address.Stored s pid e.clearing)
    (w : s.readU8 (b+ABI.accIsWritableOffset) ≠ 0 ↔ m.account.writable = true)
    (room : 104 ≤ s.stackSp.toNat) (full : reg.data.length = 215)
    (svc : m.data.length = 1698 → marginResult s o a b pid = e.address (marginSeeds owner reg m)) :
    Spec s (MakerExit.margin o a b pid s) 104 (MarginOK e owner reg m) := by
  rw [marginParts]
  apply MakerBound.guarded (header hb prog w (by decide))
  intro good
  have size : m.data.length = 1698 := good.2.2.1
  have result := marginLookup (o := o) (a := a) (pid := pid) hb.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (margin (owner := owner)
    (keyAfter ho fr) (MakerHeader.later ha fr) (MakerHeader.later hb fr) full size))

end Program.MakerExitBound
