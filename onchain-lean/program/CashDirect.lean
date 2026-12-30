import CashHost
import CashPayout

namespace Program.CashDirect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage CashSPL CashScalar CashHost

/-! Canonical deposit or clear withdrawal. A refusal is visible through the transaction
rollback projection. The SPL response premise is limited to the
constructed call. Account admission, arithmetic and effects are results. -/
structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (p : Slots)
    (r : Runtime) (y : Rows) (ix : Bytes) (w : Bool) : Prop where
  serialized : ValidSerializedInput s i xs 16
  count : xs.length = 9
  atSlots : slots i xs = p
  req : CashDecoded.request ix w
  bytes : BytesAt s (OwnerPair.message i xs) ix
  im : Images s p r y
  addr : Responses s p r y
  ordinary : CashProjection.Ordinary y
  ord : CashReturn.Order p
  direct : CashWitness.Direct y.m w
  runtime : if w then CashPayout.Space s p ∧ CashPayout.Bank s p y (amount ix)
            else Space s p ∧ Bank s p y (amount ix)

variable {s t z : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {r : Runtime} {y : Rows} {ix : Bytes} {b : Balances} {w : Bool} (h : Linked s i xs p r y ix w)

include h in
theorem admission : GovernCheck.Spec s (inspect p s) 424 (Allowed r y) := by
  apply CashAdmission.checked h.im h.addr
  have contract := h.runtime
  split at contract <;> have := contract.1.room <;> omega

include h in
theorem route (z : SvmState) :
    Cash.entry i s = .ok () z ↔
      ∃ t, inspect p s = .ok () t ∧ scalar p (amount ix) w t = .ok () z := by
  rw [CashRoute.route h.serialized (by rw [h.count];decide) h.req h.bytes,h.atSlots,h.count,
    CashWitness.split]
  have pass (t : SvmState) (pre : inspect p s = .ok () t) :
      CashWitness.choose p (amount ix) (UInt64.ofNat 9) w t = .ok () t := by
    have test := admission h
    have valid := test.iff.mp ⟨_,pre⟩
    have cap : Wire.read y.m.data 150 4 ≤ 16 := valid.2.2.1.2.2.2.2.2.2.2.1
    have im := OwnerRead.margin (after h.im.m (test.frame t pre)).bytes h.im.ms cap
    rw [CashWitness.profile im h.direct]
    rfl
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,first,v,path,last⟩
    rw [pass u first] at path
    cases path
    exact ⟨_,first,last⟩
  · rintro ⟨u,first,last⟩
    exact ⟨_,first,u,pass u first,last⟩

include h in
theorem scalarSpec (pre : inspect p s = .ok () t) :
    FundSpec.Spec t (scalar p (amount ix) w) (∃ out, Finished y (amount ix) w s.slot out)
      (fun u => ∃ out, Finished y (amount ix) w s.slot out ∧
        Effect s u p y (amount ix) w out) := by
  have checked := admission h
  have yes := checked.iff.mp ⟨_,pre⟩
  have auth := ((CashProjection.authorized r h.ordinary).mp yes).2
  apply applied h.im h.ord (checked.frame _ pre) auth yes.2.2.2.2.2.2.1
  have contract := h.runtime
  cases w
  · exact fun ready => CashSPL.transferRule h.im contract.1 (checked.frame _ pre) pre ready contract.2
  · exact CashPayout.transferRule h.im contract.1 (checked.frame _ pre) pre contract.2

include h in
theorem committed (ok : Cash.entry i s = .ok () z) :
    ∃ out, Valid r y (amount ix) s.slot w out ∧
      CashHost.run r y ix s.slot = receipt y (amount ix) s.slot w out ∧
      Effect s z p y (amount ix) w out := by
  obtain ⟨u,pre,rest⟩ := (route h z).mp ok
  obtain ⟨record,auth⟩ := (CashProjection.authorized r h.ordinary).mp ((admission h).iff.mp ⟨_,pre⟩)
  obtain ⟨out,done,effect⟩ := ((scalarSpec h pre).committed rest).2
  have valid : Valid r y (amount ix) s.slot w out := ⟨record,auth,done⟩
  exact ⟨_,valid,output h.req h.direct valid,effect⟩

include h in
theorem complete (ok : Valid r y (amount ix) s.slot w b) :
    ∃ z, Cash.entry i s = .ok () z ∧ Effect s z p y (amount ix) w b := by
  have yes := (CashProjection.authorized r h.ordinary).mpr ⟨ok.1,ok.2.1⟩
  obtain ⟨u,pre⟩ := (admission h).iff.mpr yes
  have spec := scalarSpec h pre
  obtain ⟨post,rest⟩ := spec.complete ⟨b,ok.2.2⟩
  obtain ⟨out,done,effect⟩ := (spec.committed rest).2
  have eq : out = b := (Prod.mk.inj (Option.some.inj (done.symm.trans ok.2.2))).1
  exact ⟨_,(route h post).mpr ⟨u,pre,rest⟩,eq ▸ effect⟩

include h in
theorem accepted : (∃ z, Cash.entry i s = .ok () z) ↔
    (CashHost.run r y ix s.slot).log.isSome = true := by
  rw [CashHost.accepted h.req _ _ _ h.direct]
  constructor
  · rintro ⟨_,ok⟩
    obtain ⟨_,valid,_⟩ := committed h ok
    exact ⟨_,valid⟩
  · rintro ⟨_,valid⟩
    obtain ⟨z,ok,_⟩ := complete h valid
    exact ⟨z,ok⟩

theorem accounting (valid : Valid r y (amount ix) s.slot w b) :
    CashEntry.effects (balances y) b (amount ix) w := by
  have done := (outcome r y (amount ix) s.slot s.slot w b).mpr ⟨valid.2.1,valid.2.2,rfl⟩
  cases w <;> exact ((CashEntry.execute_iff rfl).mp done).2.1

def Receipt (s : SvmState) (p : Slots) (r : Runtime) (y : Rows) (ix : Bytes) (w : Bool) (op : SvmStep Unit) :=
  let report := CashHost.run r y ix s.slot
  match op with
  | .err _ _ => report.log = none ∧ report.post = rows y ∧ OwnerReceipt.visible s op = s
  | .ok _ z => ∃ out, Valid r y (amount ix) s.slot w out ∧
      report = CashHost.receipt y (amount ix) s.slot w out ∧
      CashEntry.effects (balances y) out (amount ix) w ∧
      Effect s z p y (amount ix) w out

include h in
theorem receipt : Receipt s p r y ix w (Cash.entry i s) := by
  cases op : Cash.entry i s with
  | ok k z =>
    cases k
    obtain ⟨out,valid,report,effect⟩ := committed h op
    exact ⟨out,valid,report,accounting valid,effect⟩
  | err code z =>
    have failed : (CashHost.run r y ix s.slot).log = none := by
      cases logged : (CashHost.run r y ix s.slot).log with
      | none => rfl
      | some line =>
        obtain ⟨u,ok⟩ := (accepted h).mpr (by rw [logged];rfl)
        rw [op] at ok
        contradiction
    exact ⟨failed,CashWire.refused _ _ _ _ failed,rfl⟩

include h in
theorem conserved (ok : Cash.entry i s = .ok () z) :
    ∃ out, Effect s z p y (amount ix) w out ∧
      (balances y).wallet.toNat + (balances y).funds.vault.toNat =
        out.wallet.toNat + out.funds.vault.toNat ∧
      (balances y).wallet.toNat + (balances y).funds.cash.toNat =
        out.wallet.toNat + out.funds.cash.toNat ∧
      (balances y).funds.active.toNat - (balances y).funds.cash.toNat =
        out.funds.active.toNat - out.funds.cash.toNat ∧
      (balances y).funds.vault.toNat - (balances y).funds.active.toNat =
        out.funds.vault.toNat - out.funds.active.toNat ∧ Custody.backed out.funds = true := by
  obtain ⟨b,v,_,effect⟩ := committed h ok
  exact ⟨b,effect,CashEntry.conserved (accounting v)⟩

end Program.CashDirect
