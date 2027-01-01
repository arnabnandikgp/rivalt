import PackedPrior
import TradeAdmission

namespace Program.PackedApproval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open PackedPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k y z q dest aux slot now out : Ptr}
    {msg : Bytes} {signing market ma rec risk st page ip : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime}

def Request (rt : StartRule.Runtime) (msg : Bytes) (signing market ma rec risk st page ip : Raw)
    (actor : Key) (slot now out : Ptr) :=
  let order := PackedArguments.id msg
  let rev := revision msg
  PlaceShape.Format msg true ∧ PackedIdentity.Bound rt page ma ip ∧
  PackedTarget.Located page (order%16) order ∧
  PackedTarget.Accepted page (order%16) order (rev == 0) ∧ Matches page rec market order rev ∧
  PlaceVector.Ready ma true ∧ PlaceTerms.Policy msg ∧
  (TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧
    (PlaceIsolated.Bound ma.account.key ip rec market ∧ generation msg = word ip 129)) ∧
  Route msg signing market ma rec risk actor slot now ∧
  Prior page ip order rev (generation msg) out.toNat

structure ImagesAt (s : SvmState) (rt : StartRule.Runtime)
    (p len a b x m r d u k y z q dest aux : Ptr) (bump : UInt8)
    (msg : Bytes) (signing market ma rec risk st page ip : Raw) (actor : Key) : Prop where
  im : BytesAt s p msg
  size : len.toNat = msg.length
  h : Images s a b x m r d signing market ma rec risk actor
  ml : ma.data.length = 1698
  rl : rec.data.length = 124
  ll : market.data.length = 83
  si : BytesAt s u st.data
  sl : st.data.length = 51
  wide : risk.data.length = 243
  order : BytesAt s q page.data
  ol : page.data.length = 6349
  name : KeyAt s k ma.account.key
  account : KeyAt s dest page.account.key
  position : KeyAt s y ip.account.key
  data : BytesAt s z ip.data
  width : ip.data.length = 157
  service : ∃ addr, rt.find (PackedRule.pageSeeds ma ip (byte page 106)) = some (addr,bump) ∧
    KeyAt s aux addr

variable (c : ImagesAt s rt p len a b x m r d u k y z q dest aux bump msg
    signing market ma rec risk st page ip actor)
include c

theorem check :
    PageOrderRequest.check p len q k y z dest aux a b x m r d u slot now bump s = .ok out t ↔
    Request rt msg signing market ma rec risk st page ip actor slot now out ∧ t = s := by
  rw [PageOrderRequest.check,PageOrderRequest.checkWith,bind_ok_iff]
  simp only [PlaceDecode.complete c.im c.size]
  obtain ⟨address,find,result⟩ := c.service
  have header (v : SvmState) := PackedIdentity.header (t := v) c.order c.ol
    c.name c.position c.account find result
  by_cases fmt : PlaceShape.Format msg true
  · obtain ⟨rev,value⟩ := PackedArguments.words c.im fmt
    have gen : loadU64 p 108 s = .ok (generation msg) s := by
      have room := PlaceShape.fits fmt
      have g : s.readU64 (p+108) = generation msg := PlaceTerms.atWord c.im 108 (by omega)
      rw [← g];rfl
    have gate (v : SvmState) := TradeAdmission.selected (slot := slot) (now := now)
      (Spec := fun g => PlaceIsolated.Bound ma.account.key ip rec market ∧ g = word ip 129)
      (lookup := PlacePosition.isolated k y z r b) (t := v) c.im fmt c.h c.ml c.si c.sl c.wide
      (fun g w => by
        rw [PlaceIsolated.isolated c.name c.position c.data c.width c.h.execution c.h.recordSize
          c.h.listed (by rw [c.ll];exact Nat.le_refl _),and_assoc])
    constructor
    · rintro ⟨_,_,⟨_,rfl,rfl⟩,step⟩
      rw [bind rev,bind value,bind_ok_iff,OwnerContext.one] at step
      obtain ⟨v,ready,rest⟩ := step
      obtain ⟨pageOk,rfl⟩ := (header v).mp ready
      rw [bind_ok_iff] at rest
      obtain ⟨tail,w,pick,rest⟩ := rest
      obtain ⟨loc,allowed,_,rfl⟩ := (PackedTarget.pick c.order c.ol).mp pick
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨_,before,rest⟩ := rest
      obtain ⟨matchOk,rfl⟩ := (PackedPrior.prior c.order c.ol pick c.h.execution c.rl c.h.listed c.ll).mp before
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨v,run,final⟩ := rest
      obtain ⟨mode,policy,current,route,rfl⟩ := (gate v).mp run
      rw [bind gen,PackedPrior.remaining c.order c.ol pick c.data c.width] at final
      exact ⟨⟨fmt,pageOk,loc,allowed,matchOk,mode,policy,current,route,final.1⟩,final.2⟩
    · rintro ⟨⟨_,pageOk,loc,allowed,matchOk,mode,policy,current,route,prior⟩,same⟩
      have hit := (PackedTarget.pick c.order c.ol).mpr ⟨loc,allowed,rfl,rfl⟩
      refine ⟨_,_,⟨fmt,rfl,rfl⟩,?_⟩
      rw [bind rev,bind value,bind ((header s).mpr ⟨pageOk,rfl⟩),bind hit,
        bind ((PackedPrior.prior c.order c.ol hit c.h.execution c.rl c.h.listed c.ll).mpr ⟨matchOk,rfl⟩),
        bind ((gate s).mpr ⟨mode,policy,current,route,rfl⟩),bind gen]
      exact (PackedPrior.remaining c.order c.ol hit c.data c.width).mpr ⟨prior,same⟩
  · simp only [fmt,Request,false_and,exists_false]

/-- The witness and the account checks share the exact instruction
and margin. The address service is needed only for creation. -/
theorem withWitness {first n legacyPtr pid used marks : Ptr} {xs : List Raw}
    {legacy : Key} {prior : List Key}
    (h : LegacyUse.Inputs s first n legacyPtr pid used xs legacy rt.env.program prior)
    (derive : revision msg = 0 → ∃ b, rt.find (PackedArguments.seeds ma msg) = some (legacy,b)) :
    (PageOrderRequest.witness p len m first n legacyPtr pid used s = .ok marks s ∧
      PageOrderRequest.check p len q k y z dest aux a b x m r d u slot now bump s = .ok out t) ↔
    (Request rt msg signing market ma rec risk st page ip actor slot now out ∧
      (if revision msg = 0 then
        LegacyUse.Epoch ma (PackedArguments.id msg) ∧
        (∃ addr code, rt.find (PackedArguments.seeds ma msg) = some (addr,code) ∧
          LegacyUse.Absent xs addr rt.env.program ∧ CollectMask.Tracked marks xs (addr::prior))
       else CollectMask.Tracked marks xs prior) ∧ t = s) := by
  rw [PackedArguments.witness c.im c.size c.h.parent c.ml h,check c]
  simp only [PackedArguments.Allowed,and_true]
  constructor
  · rintro ⟨⟨_,ok⟩,full,same⟩
    refine ⟨full,?_,same⟩
    split at ok
    · rename_i yes
      obtain ⟨code,find⟩ := derive yes
      rw [ite_eq_left yes]
      exact ⟨ok.1,legacy,code,find,ok.2⟩
    · rename_i no
      rw [ite_eq_right no];exact ok
  · rintro ⟨full,ok,same⟩
    refine ⟨⟨full.1,?_⟩,full,same⟩
    split at ok
    · rename_i yes
      obtain ⟨epoch,addr,code,find,absent,mask⟩ := ok
      obtain ⟨want,eq⟩ := derive yes
      rw [eq,Option.some.injEq,Prod.mk.injEq] at find
      rw [ite_eq_left yes,find.1]
      exact ⟨epoch,absent,mask⟩
    · rename_i no
      rw [ite_eq_right no];exact ok

end Program.PackedApproval
