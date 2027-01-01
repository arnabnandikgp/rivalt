import PlacementIndividualPrefix

namespace Program.PlacementIndividualCallback
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open IndividualIdentity (Identified seeds)
open IndividualPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k q dest aux slot now out gen : Ptr}
    {msg : Bytes} {signing market ma rec risk st row : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {prepare : SolanaM Ptr}

open PlacementIndividualPrefix (Kept)

structure Input (s : SvmState) (rt : StartRule.Runtime)
    (p len a b x m r d u k q dest aux : Ptr) (bump : UInt8) (msg : Bytes)
    (signing market ma rec risk st row : Raw) (actor : Key) : Prop where
  im : BytesAt s p msg
  size : len.toNat = msg.length
  h : Images s a b x m r d signing market ma rec risk actor
  ml : ma.data.length = 1698
  rl : rec.data.length = 124
  ll : market.data.length = 83
  si : BytesAt s u st.data
  sl : st.data.length = 51
  wide : risk.data.length = 243
  order : BytesAt s q row.data
  ol : row.data.length = 390
  name : KeyAt s k ma.account.key
  account : KeyAt s dest row.account.key
  service : ∃ addr, rt.find (seeds ma.account.key row) = some (addr,bump) ∧ KeyAt s aux addr

def read (u d slot now : Ptr) (prepare : SolanaM Ptr) : SolanaM Ptr := do
  TradeSnapshot.verify u d slot now
  prepare

variable (c : Input s rt p len a b x m r d u k q dest aux bump msg signing market ma rec risk st row actor)
    (keep : ∀ g v, prepare s = .ok g v → Kept v p a b x m r d q msg signing market ma rec risk row actor)
include c keep

theorem checked (fmt : PlaceShape.Format msg false) :
    PlacePosition.check p a b x m r d slot now false (read u d slot now prepare) s = .ok () t ↔
      PlaceVector.Ready ma false ∧ PlaceTerms.Policy msg ∧
      TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧
      Route msg signing market ma rec risk actor slot now ∧ prepare s = .ok (generation msg) t := by
  have snap (v) := TradeDecision.accepted (t:=v) (slot:=slot) (now:=now) c.si c.sl c.h.oracle c.wide
  simp only [PlacePosition.check,read,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨v,start,w,policy,g,h,⟨ys,valid,done⟩,guard⟩
    obtain ⟨ready,rfl⟩ := (PlaceVector.ready c.h.parent c.ml).mp start
    obtain ⟨terms,rfl⟩ := (PlaceTerms.commands c.im fmt).mp policy
    obtain ⟨current,rfl⟩ := (snap _).mp valid
    have later := keep _ _ done
    obtain ⟨route,rfl⟩ := (PlacementIndividualPrefix.route later fmt).mp guard
    have same := (PlaceBinding.exactGeneration route).1
    rw [same] at route done
    exact ⟨ready,terms,current,route,done⟩
  · rintro ⟨ready,terms,current,route,done⟩
    have later := keep _ _ done
    exact ⟨s,(PlaceVector.ready c.h.parent c.ml).mpr ⟨ready,rfl⟩,
      s,(PlaceTerms.commands c.im fmt).mpr ⟨terms,rfl⟩,generation msg,t,
      ⟨s,(snap _).mpr ⟨current,rfl⟩,done⟩,
      (PlacementIndividualPrefix.route later fmt).mpr ⟨route,rfl⟩⟩

end Program.PlacementIndividualCallback
