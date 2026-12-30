import ActivateLane

namespace Program.ActivateReserves
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage GovernInput GovernCheck

structure Layout (s : SvmState) (d m l pid : Ptr) (e : Env) (dom terms a : Raw) : Prop where
  layout : RegisterGuard.Layout s l pid e a
  domain : Address.Stored s (AccountView.keyPtr d) dom.account.key
  market : Image s m terms
  size : terms.data.length = 83

def check (d m l pid : Ptr) : SolanaM Unit := do
  Register.layout l pid
  requireKeyEq (AccountView.dataPtr l+10) (AccountView.keyPtr d)
  SolanaM.require ((← loadU32 (AccountView.dataPtr l) 42) ==
    (← loadU32 (AccountView.dataPtr m) 42)) 6021

def Ready (e : Env) (dom terms a : Raw) :=
  Registry.layoutOK e a ∧ key a 10 = dom.account.key ∧ field a 42 4 = field terms 42 4

theorem checked {s : SvmState} {d m l pid : Ptr} {e : Env} {dom terms a : Raw}
    (h : Layout s d m l pid e dom terms a) : Spec s (check d m l pid s) 96 (Ready e dom terms a) := by
  unfold check Ready
  apply combine (b := 0) (RegisterGuard.layout h.layout)
  intro t _ frame
  have im := after h.layout.info frame
  have link := GovernInput.linked im (keyAfter h.domain frame) 10 (by rw [h.layout.size];decide)
  have left : (t.readU32 (AccountView.dataPtr l+42)).toNat = Wire.read a.data 42 4 :=
    read32 im.bytes 42 (by rw [h.layout.size];decide)
  have right : (t.readU32 (AccountView.dataPtr m+42)).toNat = Wire.read terms.data 42 4 :=
    read32 (after h.market frame).bytes 42 (by rw [h.size];decide)
  have idx : t.readU32 (AccountView.dataPtr l+42) = t.readU32 (AccountView.dataPtr m+42) ↔
      field a 42 4 = field terms 42 4 := by
    rw [← UInt32.toNat_inj,left,right]
    change decode (field a 42 4) = decode (field terms 42 4) ↔ _
    have x := (Output.recover (field a 42 4)).2
    have y := (Output.recover (field terms 42 4)).2
    rw [show (field a 42 4).length = 4 by simp [field,h.layout.size]] at x
    rw [show (field terms 42 4).length = 4 by simp [field,h.size]] at y
    exact ⟨fun z => x.symm.trans ((congrArg (encode 4) z).trans y),congrArg decode⟩
  apply asSpec
  intro u
  simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,loadU32,rawLoadU32,
    SvmStep.ok.injEq,beq_iff_eq]
  rw [show UInt64.ofNat 10 = 10 by rfl] at link
  grind

theorem fee (e : Env) (m a : Raw) :
    ActivateLane.Ready e m a false ↔
      Governance.record e a [Creation.seed "fee",field m 42 4,Creation.zeros 2]
        69 [231,187,47,162,156,68,221,219] = true ∧ key a 10 = m.account.key ∧
      Wire.read a.data 42 2 = 0 := by
  simp only [ActivateLane.Ready,ActivateLane.kind,ActivateLane.Allowed,ActivateLaneKey.seeds,
    Header,GovernContract.record_iff,GovernContract.Record,Bool.false_eq_true,ite_false,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,k,addr,b⟩;exact ⟨pr,ex,sz,tag,ver,addr,k,b⟩
  · rintro ⟨pr,ex,sz,tag,ver,addr,k,b⟩;exact ⟨pr,ex,sz,tag,ver,k,addr,b⟩

theorem budget (e : Env) (m a : Raw) :
    ActivateLane.Ready e m a true ↔
      Governance.record e a [Creation.seed "exposure_cap",field m 42 4,Creation.zeros 2]
        76 [40,78,157,206,244,6,41,70] = true ∧ key a 10 = m.account.key ∧
      0 < word a 60 ∧ word a 60 ≤ word a 42 := by
  simp only [ActivateLane.Ready,ActivateLane.kind,ActivateLane.Allowed,ActivateLaneKey.seeds,
    Header,GovernContract.record_iff,GovernContract.Record,ite_true,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,k,addr,b⟩;exact ⟨pr,ex,sz,tag,ver,addr,k,b⟩
  · rintro ⟨pr,ex,sz,tag,ver,addr,k,b⟩;exact ⟨pr,ex,sz,tag,ver,k,addr,b⟩

theorem host (e : Env) (d m i f b l : Raw) :
    Activation.reserves e d m i f b l = true ↔
    ActivateInsurance.Ready e m i ∧ ActivateLane.Ready e m f false ∧
      ActivateLane.Ready e m b true ∧ Ready e d m l := by
  rw [fee,budget]
  simp only [ActivateInsurance.Ready,Ready,Activation.reserves,Bool.and_eq_true,beq_iff_eq,
    decide_eq_true_eq,and_assoc]

end Program.ActivateReserves
