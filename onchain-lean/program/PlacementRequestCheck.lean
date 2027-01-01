import PlacementCallback

namespace Program.PlacementRequestCheck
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

open PlacementCallback (Preserved read)
variable (c : ImagesAt s rt p len a b x m r d u k y z q dest aux bump msg
    signing market ma rec risk st page ip actor)
    (keep : ∀ v, prepare s = .ok () v →
      Preserved v p a b x m r d q z msg signing market ma rec risk page ip actor)
include c keep

theorem check :
    PageOrderRequest.checkWith p len q k y z dest aux a b x m r d slot now bump
        (read u d slot now k y z r b prepare) s = .ok out t ↔
    Request rt msg signing market ma rec risk st page ip actor slot now out ∧ prepare s = .ok () t := by
  rw [PageOrderRequest.checkWith,bind_ok_iff]
  simp only [PlaceDecode.complete c.im c.size]
  obtain ⟨address,find,result⟩ := c.service
  have header (v : SvmState) := PackedIdentity.header (t:=v) c.order c.ol
    c.name c.position c.account find result
  by_cases fmt : PlaceShape.Format msg true
  · obtain ⟨rev,value⟩ := PackedArguments.words c.im fmt
    have gen (v : SvmState) (done : prepare s = .ok () v) :
        loadU64 p 108 v = .ok (generation msg) v := by
      have room := PlaceShape.fits fmt
      have g : v.readU64 (p+108) = generation msg :=
        PlaceTerms.atWord (keep _ done).im 108 (by omega)
      rw [← g];rfl
    have gate (v : SvmState) := PlacementCallback.checked (slot:=slot) (now:=now) (t:=v) c keep fmt
    constructor
    · rintro ⟨_,_,⟨_,rfl,rfl⟩,step⟩
      rw [bind rev,bind value,bind_ok_iff,OwnerContext.one] at step
      obtain ⟨v,ready,rest⟩ := step
      obtain ⟨pageOk,rfl⟩ := (header v).mp ready
      rw [bind_ok_iff] at rest
      obtain ⟨tail,w,pick,rest⟩ := rest
      obtain ⟨loc,allowed,whereAt,rfl⟩ := (PackedTarget.pick c.order c.ol).mp pick
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨_,before,rest⟩ := rest
      obtain ⟨matchOk,rfl⟩ := (PackedPrior.prior c.order c.ol pick c.h.execution c.rl c.h.listed c.ll).mp before
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨v,run,final⟩ := rest
      obtain ⟨mode,policy,current,route,done⟩ := (gate v).mp run
      have later := keep v done
      have again := (PackedTarget.pick later.order c.ol).mpr ⟨loc,allowed,whereAt,rfl⟩
      rw [bind (gen v done),PackedPrior.remaining later.order c.ol again later.data c.width] at final
      obtain ⟨prior,rfl⟩ := final
      exact ⟨⟨fmt,pageOk,loc,allowed,matchOk,mode,policy,current,route,prior⟩,done⟩
    · rintro ⟨⟨_,pageOk,loc,allowed,matchOk,mode,policy,current,route,prior⟩,done⟩
      have hit := (PackedTarget.pick c.order c.ol).mpr ⟨loc,allowed,rfl,rfl⟩
      have later := keep t done
      have again := (PackedTarget.pick later.order c.ol).mpr ⟨loc,allowed,rfl,rfl⟩
      refine ⟨_,_,⟨fmt,rfl,rfl⟩,?_⟩
      rw [bind rev,bind value,bind ((header s).mpr ⟨pageOk,rfl⟩),bind hit,
        bind ((PackedPrior.prior c.order c.ol hit c.h.execution c.rl c.h.listed c.ll).mpr ⟨matchOk,rfl⟩),
        bind ((gate t).mpr ⟨mode,policy,current,route,done⟩),bind (gen t done)]
      exact (PackedPrior.remaining later.order c.ol again later.data c.width).mpr ⟨prior,rfl⟩
  · simp only [fmt,Request,false_and,exists_false]

end Program.PlacementRequestCheck
