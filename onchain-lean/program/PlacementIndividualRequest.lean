import PlacementIndividualCallback

namespace Program.PlacementIndividualRequest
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

open PlacementIndividualCallback (Input read checked)

/-- The callback is responsible for the position generation. Request
authorization compares its actual return value to the signed field. -/
def Terms (rt : StartRule.Runtime) (msg : Bytes) (signing market ma rec risk st row : Raw)
    (actor : Key) (slot now out : Ptr) :=
  PlaceShape.Format msg false ∧ Identified rt ma.account.key row ∧
  Matches row rec market (revision msg) ∧ PlaceVector.Ready ma false ∧ PlaceTerms.Policy msg ∧
  TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧
  Route msg signing market ma rec risk actor slot now ∧
  Prior row (revision msg) (generation msg) (word ma 91) out.toNat

variable (c : Input s rt p len a b x m r d u k q dest aux bump msg signing market ma rec risk st row actor)
    (keep : ∀ g v, prepare s = .ok g v → Kept v p a b x m r d q msg signing market ma rec risk row actor)
include c keep

theorem check :
    CrossRequest.checkWith p len q k dest aux a b x m r d slot now bump
      (PlacementIndividualCallback.read u d slot now prepare) s = .ok out t ↔
      Terms rt msg signing market ma rec risk st row actor slot now out ∧
      prepare s = .ok (generation msg) t := by
  rw [CrossRequest.checkWith,bind_ok_iff]
  simp only [PlaceDecode.complete c.im c.size]
  obtain ⟨addr,find,result⟩ := c.service
  have load (v : SvmState) (ptr : Ptr) :=
    IndividualIdentity.load (t := v) (out := ptr) rt c.order c.ol c.name c.account find result
  by_cases fmt : PlaceShape.Format msg false
  · have gen (v) (done : prepare s = .ok (generation msg) v) :
        loadU64 p 108 v = .ok (generation msg) v := by
      have room := PlaceShape.fits fmt
      have g : v.readU64 (p+108) = generation msg :=
        PlaceTerms.atWord (keep _ _ done).im 108 (by omega)
      rw [← g];rfl
    have rev : loadU64 (atOffset p (PlaceShape.revision msg)) 0 s = .ok (revision msg) s := by
      rw [loadU64_ok_iff,UInt64.add_zero,PlaceTerms.atWord c.im _ fmt.2.2];exact ⟨rfl,rfl⟩
    have gate (v) := checked (slot:=slot) (now:=now) (t:=v) c keep fmt
    constructor
    · rintro ⟨_,_,⟨_,rfl,rfl⟩,step⟩
      rw [bind rev,bind_ok_iff] at step
      obtain ⟨tail,v,read,rest⟩ := step
      obtain ⟨id,rfl,rfl⟩ := (load v tail).mp read
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨_,before,rest⟩ := rest
      obtain ⟨matchOk,rfl⟩ := (IndividualPrior.prior c.order c.ol id.1 c.h.execution c.rl
        c.h.listed c.ll).mp before
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨w,run,final⟩ := rest
      obtain ⟨ready,policy,current,route,done⟩ := (gate w).mp run
      have later := keep _ _ done
      rw [bind (gen _ done),bind (PlacementIndividualPrefix.aggregate later),
        IndividualPrior.remaining later.order c.ol id.1] at final
      obtain ⟨prior,rfl⟩ := final
      exact ⟨⟨fmt,id,matchOk,ready,policy,current,route,prior⟩,done⟩
    · rintro ⟨⟨_,id,matchOk,ready,policy,current,route,prior⟩,done⟩
      have later := keep _ _ done
      refine ⟨_,_,⟨fmt,rfl,rfl⟩,?_⟩
      rw [bind rev,bind ((load s _).mpr ⟨id,rfl,rfl⟩),
        bind ((IndividualPrior.prior c.order c.ol id.1 c.h.execution c.rl
          c.h.listed c.ll).mpr ⟨matchOk,rfl⟩),
        bind ((gate t).mpr ⟨ready,policy,current,route,done⟩),bind (gen _ done),
        bind (PlacementIndividualPrefix.aggregate later)]
      exact (IndividualPrior.remaining later.order c.ol id.1).mpr ⟨prior,rfl⟩
  · simp only [fmt,Terms,false_and,exists_false]

end Program.PlacementIndividualRequest
