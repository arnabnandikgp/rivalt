import PlacementRequestImage

namespace Program.PlacementCallback
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open PackedBytes (atOffset)
open CollectSequence (bind)
open RouteAccepted (Images)
open PackedApproval (ImagesAt Request)
variable {s t : SvmState} {p len a b x m r d u k y z q dest aux slot now out : Ptr}
    {msg : Bytes} {signing market ma rec risk st page ip : Raw} {actor : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {prepare : SolanaM Unit}

/-- The callback may change its scratch area. Only these reads recur
between the end of the callback and the reservation calculation. -/
structure Preserved (s : SvmState) (p a b x m r d q z : Ptr) (msg : Bytes)
    (signing market ma rec risk page ip : Raw) (actor : Key) : Prop where
  im : BytesAt s p msg
  h : Images s a b x m r d signing market ma rec risk actor
  order : BytesAt s q page.data
  data : BytesAt s z ip.data

def read (u d slot now k y z r b : Ptr) (prepare : SolanaM Unit) : SolanaM Ptr := do
  TradeSnapshot.verify u d slot now
  let gen ← PlacePosition.isolated k y z r b
  prepare
  pure gen

variable (c : ImagesAt s rt p len a b x m r d u k y z q dest aux bump msg
    signing market ma rec risk st page ip actor)
    (keep : ∀ v, prepare s = .ok () v →
      Preserved v p a b x m r d q z msg signing market ma rec risk page ip actor)
include c keep

theorem checked (fmt : PlaceShape.Format msg true) :
    PlacePosition.check p a b x m r d slot now true (read u d slot now k y z r b prepare) s =
        .ok () t ↔
      PlaceVector.Ready ma true ∧ PlaceTerms.Policy msg ∧
      (TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧
        (PlaceIsolated.Bound ma.account.key ip rec market ∧ generation msg = word ip 129)) ∧
      Route msg signing market ma rec risk actor slot now ∧ prepare s = .ok () t := by
  have isolated (g v) := PlaceIsolated.isolated (out:=g) (t:=v)
    c.name c.position c.data c.width c.h.execution c.h.recordSize c.h.listed (Nat.le_of_eq c.ll.symm)
  have snap (v) := TradeDecision.accepted (t:=v) (slot:=slot) (now:=now) c.si c.sl c.h.oracle c.wide
  simp only [PlacePosition.check,read,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨v,start,w,policy,gen,h,⟨ys,valid,g,zt,hit,j,done,kind,same⟩,guard⟩
    obtain ⟨ready,rfl⟩ := (PlaceVector.ready c.h.parent c.ml).mp start
    obtain ⟨terms,rfl⟩ := (PlaceTerms.commands c.im fmt).mp policy
    obtain ⟨current,rfl⟩ := (snap _).mp valid
    obtain ⟨bound,eq,rfl⟩ := (isolated _ _).mp hit
    subst h
    subst gen
    have later := keep _ done
    obtain ⟨route,rfl⟩ := (RouteRule.result (RouteAccepted.placement later.im fmt later.h)).mp guard
    have same := (PlaceBinding.exactGeneration route).1
    rw [same] at route eq
    exact ⟨ready,terms,⟨current,bound,eq⟩,route,done⟩
  · rintro ⟨ready,terms,⟨current,bound,eq⟩,route,done⟩
    have later := keep _ done
    exact ⟨s,(PlaceVector.ready c.h.parent c.ml).mpr ⟨ready,rfl⟩,
      s,(PlaceTerms.commands c.im fmt).mpr ⟨terms,rfl⟩,generation msg,t,
      ⟨s,(snap _).mpr ⟨current,rfl⟩,generation msg,s,(isolated _ _).mpr ⟨bound,eq,rfl⟩,t,done,rfl,rfl⟩,
      (RouteRule.result (RouteAccepted.placement later.im fmt later.h)).mpr ⟨route,rfl⟩⟩

end Program.PlacementCallback
