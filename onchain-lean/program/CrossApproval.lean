import CrossRequest
import IndividualPrior

namespace Program.CrossApproval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open IndividualIdentity (Identified seeds)
open IndividualPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k q dest aux slot now out : Ptr}
    {msg : Bytes} {signing market ma rec risk st row : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime}

def revision (msg : Bytes) := PlaceTerms.word msg (PlaceShape.revision msg)

def Request (rt : StartRule.Runtime) (msg : Bytes) (signing market ma rec risk st row : Raw)
    (actor : Key) (slot now out : Ptr) :=
  PlaceShape.Format msg false ∧ Identified rt ma.account.key row ∧
  Matches row rec market (revision msg) ∧ PlaceVector.Ready ma false ∧ PlaceTerms.Policy msg ∧
  (TradeDecision.Valid st risk slot.toNat now.toBitVec.toInt ∧
    PlaceCross.Bound ma rec market (generation msg)) ∧
  Route msg signing market ma rec risk actor slot now ∧
  Prior row (revision msg) (generation msg) (word ma 91) out.toNat

theorem check (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (h : Images s a b x m r d signing market ma rec risk actor)
    (ml : ma.data.length = 1698) (rl : rec.data.length = 124)
    (ll : market.data.length = 83) (si : BytesAt s u st.data)
    (sl : st.data.length = 51) (wide : risk.data.length = 243)
    (order : BytesAt s q row.data) (ol : row.data.length = 390)
    (name : KeyAt s k ma.account.key) (account : KeyAt s dest row.account.key)
    (find : rt.find (seeds ma.account.key row) = some (address,bump))
    (result : KeyAt s aux address) :
    CrossRequest.check p len q k dest aux a b x m r d u slot now bump s = .ok out t ↔
    Request rt msg signing market ma rec risk st row actor slot now out ∧ t = s := by
  rw [CrossRequest.check,CrossRequest.checkWith,bind_ok_iff]
  simp only [PlaceDecode.complete im size]
  have load (v : SvmState) (ptr : Ptr) :=
    IndividualIdentity.load (t := v) (out := ptr) rt order ol name account find result
  by_cases fmt : PlaceShape.Format msg false
  · have gen : loadU64 p 108 s = .ok (generation msg) s := by
      have room := PlaceShape.fits fmt
      have g : s.readU64 (p+108) = generation msg := PlaceTerms.atWord im 108 (by omega)
      rw [← g];rfl
    have rev : loadU64 (atOffset p (PlaceShape.revision msg)) 0 s = .ok (revision msg) s := by
      rw [loadU64_ok_iff,UInt64.add_zero,PlaceTerms.atWord im _ fmt.2.2];exact ⟨rfl,rfl⟩
    have value : loadU64 m 91 s = .ok (word ma 91) s := by
      have eq : s.readU64 (m+91) = word ma 91 := OwnerRead.wordAt h.parent 91 (by omega)
      rw [← eq];rfl
    have gate (v : SvmState) := TradeAdmission.selected (slot := slot) (now := now)
      (Spec := PlaceCross.Bound ma rec market) (lookup := PlacePosition.cross k m r b)
      (t := v) im fmt h ml si sl wide
      (fun _ _ => PlaceCross.cross h.parent ml name h.execution h.recordSize h.listed (by omega))
    constructor
    · rintro ⟨_,_,⟨_,rfl,rfl⟩,step⟩
      rw [bind rev,bind_ok_iff] at step
      obtain ⟨tail,v,read,rest⟩ := step
      obtain ⟨id,rfl,rfl⟩ := (load v tail).mp read
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨_,before,rest⟩ := rest
      obtain ⟨matchOk,rfl⟩ := (IndividualPrior.prior order ol id.1 h.execution rl h.listed ll).mp before
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨w,run,final⟩ := rest
      obtain ⟨ready,policy,current,route,rfl⟩ := (gate w).mp run
      rw [bind gen,bind value,IndividualPrior.remaining order ol id.1] at final
      exact ⟨⟨fmt,id,matchOk,ready,policy,current,route,final.1⟩,final.2⟩
    · rintro ⟨⟨_,id,matchOk,ready,policy,current,route,prior⟩,same⟩
      refine ⟨_,_,⟨fmt,rfl,rfl⟩,?_⟩
      rw [bind rev,bind ((load s _).mpr ⟨id,rfl,rfl⟩),
        bind ((IndividualPrior.prior order ol id.1 h.execution rl h.listed ll).mpr ⟨matchOk,rfl⟩),
        bind ((gate s).mpr ⟨ready,policy,current,route,rfl⟩),bind gen,bind value]
      exact (IndividualPrior.remaining order ol id.1).mpr ⟨prior,same⟩
  · simp only [fmt,Request,false_and,exists_false]

end Program.CrossApproval
