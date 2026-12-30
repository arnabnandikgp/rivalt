import LaneStartMarket

namespace Program.LaneStartBindings
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open LaneStartWire
open LaneEndAuthority (RegOK BudgetOK env)
open MakerExitRequest (registrationSeeds marginSeeds)
open LaneEndWire (budgetSeeds)
variable {s t u : SvmState} {o r m k b pid prod code : Ptr}
    {owner reg ma market budget producer programData : Raw} {e : FirmRule.Env}

def mode (m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (AccountView.dataPtr m) 78) == 0) 6014

def tie (b k : Ptr) : SolanaM Unit :=
  requireKeyEq (AccountView.dataPtr b+10) (AccountView.keyPtr k) 2001

theorem rootMode (im : MakerHeader.Image s m ma) (size : ma.data.length = 1698) (t : SvmState) :
    mode m s = .ok () t ↔ byte ma 78 = 0 ∧ t = s := by
  have val : s.mem (AccountView.dataPtr m+78) = byte ma 78 := AccountImage.asByte im.bytes 78 (by omega)
  simp [mode,bind_ok_iff,require_ok_iff,val]
  intro _
  exact eq_comm

theorem marketLink (im : MakerHeader.Image s b budget) (size : budget.data.length = 76)
    (id : Address.Stored s (name k) market.account.key) (t : SvmState) :
    tie b k s = .ok () t ↔ key budget 10 = market.account.key ∧ t = s := by
  have stored : AccountImage.KeyAt s (data b+10) (key budget 10) := AccountImage.asKey im.bytes 10 (by omega)
  simp [tie,requireKeyEq_ok_iff,AccountImage.keyEq stored id.bytes.data,eq_comm]

theorem linked (im : MakerHeader.Image s r reg) (size : reg.data.length = 215)
    (p : OwnerAdmission.Meta s prod producer) (c : OwnerAdmission.Meta s code programData)
    (t : SvmState) :
    LaneStartAccess.linked r prod code s = .ok () t ↔
      (key reg 110 = producer.account.key ∧ key reg 142 = programData.account.key) ∧ t = s := by
  have execKey : AccountImage.KeyAt s (data r+110) (key reg 110) := AccountImage.asKey im.bytes 110 (by omega)
  have dataKey : AccountImage.KeyAt s (data r+142) (key reg 142) := AccountImage.asKey im.bytes 142 (by omega)
  simp [LaneStartAccess.linked,OwnerContext.one,bind_ok_iff,requireKeyEq_ok_iff,
    requireNonDup_ok_iff,p.marker,c.marker,AccountImage.keyEq execKey p.address.bytes.data,
    and_assoc]
  intro _
  constructor
  · rintro ⟨rfl,h⟩
    exact ⟨(AccountImage.keyEq dataKey c.address.bytes.data).mp h,rfl⟩
  · rintro ⟨h,rfl⟩
    exact ⟨rfl,(AccountImage.keyEq dataKey c.address.bytes.data).mpr h⟩

def right (e : FirmRule.Env) (o r m k b : Raw) :=
  RegOK e o r m ∧ MakerExitBound.MarginOK (env e) o r m ∧ byte m 78 = 0 ∧
    (e.address (marketSeeds k) = some k.account.key ∧ key k 10 = key m 10 ∧ byte k 8 = 7) ∧
    BudgetOK e b k ∧ key b 10 = k.account.key

theorem equivalent {gov cfg sys : Raw}
    (before : headers e gov owner cfg reg ma market budget sys = true) :
    identities e gov owner cfg reg ma market budget producer programData = true ↔
    FirmWriteRule.permission e gov cfg = true ∧
    (key reg 110 = producer.account.key ∧ key reg 142 = programData.account.key) ∧
    right e owner reg ma market budget := by
  have regTag : encode 8 (0x420dd5c7976ac4e7 : Ptr).toNat = MakerExitRule.tag := rfl
  have maTag : encode 8 (0x30a1c450c38e1198 : Ptr).toNat = MakerExitRequest.marginTag := rfl
  have bTag : encode 8 (0x462906f4ce9d4e28 : Ptr).toNat = LaneEndWire.budgetTag := rfl
  simp only [headers,identities,right,RegOK,BudgetOK,MakerExitBound.MarginOK,env,
    MakerExitIdentity.Registration,MakerExitIdentity.Margin,MakerExitHeader.Valid,
    FirmPermitHeader.Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,
    regTag,maTag,bTag,decide_eq_true_eq] at *
  grind

end Program.LaneStartBindings
