import TopUpInsuranceSeeds

namespace Program.TopUpInsuranceAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots slots resolve)
open BankSlot (Slot)
variable {q : Slots} {r : Row}
open JournalOpenSpace (Parent)
open JournalOpenAddress (domainSpec marketSpec fields)
open JournalOpenRule (tied domain market)
open GovernLookup (domainResult marketResult)
open TopUpInsuranceSeeds (lookup vaultKey)
open TopUpInsuranceHeader (Images)
open GovernCheck (Spec combine asSpec)
open GovernInput (Frame keyAfter)
variable {a : Ptr} {used : Nat}

structure Inputs (s : SvmState) (q : Slots) (a : Ptr) (b : Bundle) : Prop where
  domain : Parent s q.domain b.domain
  market : Parent s q.market b.market
  ins : Parent s q.ins b.ins
  mint : Address.Stored s (keyPtr q.mint) b.mint.raw.account.key
  auth : Address.Stored s (keyPtr a) b.auth.raw.account.key
  g : Address.Stored s (keyPtr q.g) b.g.raw.account.key
  vault : Parent s q.vault b.vault
  source : Parent s q.source b.source

theorem inputs (im : Images s q rt b) : Inputs s q (resolve s q) b :=
  ⟨⟨im.domain.info.address,im.domain.data,Nat.le_trans im.low im.domain.high⟩,
   ⟨im.market.info.address,im.market.data,Nat.le_trans im.low im.market.high⟩,
   ⟨im.ins.info.address,im.ins.data,Nat.le_trans im.low im.ins.high⟩,
   im.mint.info.address,im.auth,im.g.info.address,
   ⟨im.vault.info.address,im.vault.data,Nat.le_trans im.low im.vault.high⟩,
   ⟨im.source.info.address,im.source.data,Nat.le_trans im.low im.source.high⟩⟩

theorem Inputs.later (im : Inputs s q a b) (fr : Frame s t used) : Inputs t q a b :=
  ⟨im.domain.later fr,im.market.later fr,im.ins.later fr,keyAfter im.mint fr,keyAfter im.auth fr,
    keyAfter im.g fr,im.vault.later fr,im.source.later fr⟩

abbrev base (q : Slots) := TopUpInsurance.parents q.domain q.market q.mint q.pid
abbrev fund (q : Slots) (a : Ptr) := TopUpInsurance.reserve q.market q.ins q.mint a q.vault q.pid
abbrev insuranceKey (q : Slots) :=
  TopUpInsurance.derive q.market q.ins q.pid (dataPtr q.ins+9) 0x736e69 3
abbrev signerKey (q : Slots) (a : Ptr) :=
  TopUpInsurance.derive q.market a q.pid (dataPtr q.ins+75) 0x687475615f736e69 8

/-- Address services return exactly the results on the seeds and stored
bumps in the signed rows. No address equality or success is assumed. -/
structure BaseService (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  dom : domainResult s q.domain q.pid = rt.env.derive (domain b.domain.raw)
  mkt : ∀ t, ProducerEnroll.domain q.domain q.pid s = .ok () t →
    marketResult t q.market q.pid = rt.env.derive (market b.market.raw)

structure FundService (s : SvmState) (q : Slots) (a : Ptr) (rt : StartRule.Runtime)
    (b : Bundle) : Prop where
  ins : lookup s q.market q.pid (dataPtr q.ins+9) 0x736e69 3 =
    rt.env.derive [Creation.seed "ins",mid b,[byte b.ins.raw 9]]
  auth : ∀ t, insuranceKey q s = .ok () t →
    lookup t q.market q.pid (dataPtr q.ins+75) 0x687475615f736e69 8 =
      rt.env.derive [Creation.seed "ins_auth",mid b,[byte b.ins.raw 75]]
  vault : ∀ t u, insuranceKey q s = .ok () t → signerKey q a t = .ok () u →
    vaultKey u q.market q.ins q.mint q.pid =
      rt.env.derive [Creation.seed "ins_vault",mid b,asBytes b.mint.raw.account.key,[byte b.ins.raw 74]]

structure Service (s : SvmState) (q : Slots) (a : Ptr) (rt : StartRule.Runtime)
    (b : Bundle) : Prop where
  base : BaseService s q rt b
  fund : ∀ t, TopUpInsuranceAddress.base q s = .ok () t → FundService t q a rt b

theorem checked (im : Inputs s q a b) (head : typed rt b)
    (service : BaseService s q rt b) (room : 176 ≤ s.stackSp.toNat) :
    Spec s (base q s) 176 (parents rt b) := by
  have same : base q = (do
      ProducerEnroll.domain q.domain q.pid
      JournalOpen.market q.domain q.market q.pid
      requireKeyEq (dataPtr q.domain+12) (keyPtr q.mint) 6003 : SolanaM Unit) := by
    simp only [base,TopUpInsurance.parents,FeeOpen.address,JournalOpen.market,GovernRole.assoc]
  rw [same]
  have wide := head.1.2.2.1
  have dom := domainSpec (pid:=q.pid) im.domain wide (by omega)
  rw [service.dom] at dom
  refine GovernCheck.change (P:=
    (rt.env.derive (domain b.domain.raw) = some b.domain.raw.account.key ∧ byte b.domain.raw 8 = 7) ∧
    (rt.env.derive (market b.market.raw) = some b.market.raw.account.key ∧ tied b.market b.domain) ∧
    key b.domain.raw 12 = b.mint.raw.account.key) ?_ ?_
  · refine combine (b:=88) dom ?_
    intro t c fc
    have level := fc.level
    have a := im.later fc
    have mkt := marketSpec (pid:=q.pid) (b:=b.domain) a.domain.key a.market head.2.1.2.2.1 (by omega)
    rw [service.mkt t c] at mkt
    refine combine (b:=0) mkt ?_
    intro u _ fm
    have src := a.later fm
    have denomination : AccountImage.KeyAt u (dataPtr q.domain+12) (key b.domain.raw 12) :=
      AccountImage.asKey src.domain.bytes 12 (by omega)
    apply asSpec
    intro w
    rw [requireKeyEq_ok_iff,AccountImage.keyEq denomination src.mint.bytes.data]
  · simp only [tied,parents,and_assoc]
    rfl

theorem reserveChecked (im : Inputs s q a b) (head : typed rt b)
    (service : FundService s q a rt b) (room : 288 ≤ s.stackSp.toNat) :
    Spec s (fund q a s) 288 (reserve rt b) := by
  have same : fund q a = (do
      insuranceKey q
      FirmEnrollProtocol.check q.market q.ins
      signerKey q a
      TopUpInsurance.vault q.market q.ins q.mint q.vault q.pid
      requireKeyEq (dataPtr q.ins+42) (keyPtr q.vault) 6013 : SolanaM Unit) := by
    simp only [fund,TopUpInsurance.reserve,FirmEnrollProtocol.check,GovernRole.assoc]
  rw [same]
  have wide := head.2.2.1.2.2.1
  have ins := TopUpInsuranceSeeds.derived (m:=q.market) (pid:=q.pid) (addr:=dataPtr q.ins+9)
    (tag:=0x736e69) (width:=3) im.ins.key (by omega)
  rw [service.ins] at ins
  refine GovernCheck.change (P:=
    rt.env.derive [Creation.seed "ins",mid b,[byte b.ins.raw 9]] = some b.ins.raw.account.key ∧
    tied b.ins b.market ∧
    rt.env.derive [Creation.seed "ins_auth",mid b,[byte b.ins.raw 75]] = some b.auth.raw.account.key ∧
    rt.env.derive [Creation.seed "ins_vault",mid b,asBytes b.mint.raw.account.key,[byte b.ins.raw 74]] =
      some b.vault.raw.account.key ∧ key b.ins.raw 42 = b.vault.raw.account.key) ?_ ?_
  · refine combine (b:=200) ins ?_
    intro t c fc
    have level := fc.level
    have r := im.later fc
    refine GovernCheck.before (fields (b:=b.market) r.market.key r.ins (by omega)) ?_
    have auth := TopUpInsuranceSeeds.derived (m:=q.market) (pid:=q.pid) (addr:=dataPtr q.ins+75)
      (tag:=0x687475615f736e69) (width:=8) r.auth (by omega)
    rw [service.auth t c] at auth
    refine combine (b:=112) auth ?_
    intro u d fd
    have ld := fd.level
    have k := r.later fd
    have vault := TopUpInsuranceSeeds.vault (m:=q.market) (pid:=q.pid) (i:=q.ins)
      (mint:=q.mint) k.vault.key (by omega)
    rw [service.vault t u c d] at vault
    refine combine (b:=0) vault ?_
    intro v _ f
    have dst := k.later f
    have link : AccountImage.KeyAt v (dataPtr q.ins+42) (key b.ins.raw 42) :=
      AccountImage.asKey dst.ins.bytes 42 (by omega)
    apply asSpec
    intro w
    rw [requireKeyEq_ok_iff,AccountImage.keyEq link dst.vault.key.bytes.data]
  · simp only [tied,reserve,and_assoc]

theorem accountsChecked (im : Inputs s q a b) (head : assets b) (t : SvmState) :
    TopUpInsurance.accounts q.g q.mint a q.vault q.source s = .ok () t ↔ accounts b ∧ t = s := by
  have v := head.2.2.2.2.1.2.2.1
  have w := head.2.2.2.2.2.2.2.1
  have vm : AccountImage.KeyAt s (dataPtr q.vault) (key b.vault.raw 0) := by
    simpa using AccountImage.asKey im.vault.bytes 0 (by omega)
  have va : AccountImage.KeyAt s (dataPtr q.vault+32) (key b.vault.raw 32) :=
    AccountImage.asKey im.vault.bytes 32 (by omega)
  have wm : AccountImage.KeyAt s (dataPtr q.source) (key b.source.raw 0) := by
    simpa using AccountImage.asKey im.source.bytes 0 (by omega)
  have wa : AccountImage.KeyAt s (dataPtr q.source+32) (key b.source.raw 32) :=
    AccountImage.asKey im.source.bytes 32 (by omega)
  simp [TopUpInsurance.accounts,accounts,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    AccountImage.keyEq vm im.mint.bytes.data,AccountImage.keyEq va im.auth.bytes.data,
    AccountImage.keyEq wm im.mint.bytes.data,and_assoc]
  have eq := AccountImage.keyEq wa im.g.bytes.data
  grind

theorem all (im : Inputs s q a b) (hd : typed rt b) (cash : assets b)
    (service : Service s q a rt b) (room : 464 ≤ s.stackSp.toNat) :
    Spec s (TopUpInsuranceWire.identify q a s) 464 (parents rt b ∧ reserve rt b ∧ accounts b) := by
  unfold TopUpInsuranceWire.identify
  refine combine (b:=288) (checked im hd service.base (by omega)) ?_
  intro t c fc
  have level := fc.level
  have src := im.later fc
  refine combine (b:=0) (reserveChecked src hd (service.fund t c) (by omega)) ?_
  exact fun _ _ f => asSpec (accountsChecked (src.later f) cash)

end Program.TopUpInsuranceAddress
