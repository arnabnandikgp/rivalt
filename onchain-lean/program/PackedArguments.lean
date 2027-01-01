import PageOrderRequest
import LegacyUse
import PackedBytes

namespace Program.PackedArguments
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceShape (Format revision)
open PackedBytes (atOffset)
open CollectSequence (bind)
open CollectMask (Tracked)
variable {s t : SvmState} {p len m first n q pid used out : Ptr}
    {msg : Bytes} {ma : Raw} {xs : List Raw} {legacy owner : Key} {prior : List Key}

def id (msg : Bytes) := PlaceTerms.word msg (revision msg+8)

def seeds (ma : Raw) (msg : Bytes) : List Bytes :=
  [[114,101,115,116,105,110,103],Governance.asBytes ma.account.key,
    (msg.drop (revision msg+8)).take 8]

def Allowed (ma : Raw) (msg : Bytes) (xs : List Raw) (legacy owner : Key)
    (prior : List Key) (bits : Ptr) : Prop :=
  if CrossApproval.revision msg = 0 then
    LegacyUse.Epoch ma (id msg) ∧ LegacyUse.Absent xs legacy owner ∧ Tracked bits xs (legacy::prior)
  else Tracked bits xs prior

theorem words (im : BytesAt s p msg) (fmt : Format msg true) :
    loadU64 (atOffset p (revision msg)) 0 s = .ok (CrossApproval.revision msg) s ∧
    loadU64 (atOffset p (revision msg)) 8 s = .ok (id msg) s := by
  have bound : revision msg+16 ≤ msg.length := fmt.2.2
  constructor
  · rw [loadU64_ok_iff,UInt64.add_zero,PlaceTerms.atWord im _ (by omega)];exact ⟨rfl,rfl⟩
  · have offset : atOffset p (revision msg)+8 = atOffset p (revision msg+8) :=
      PackedBytes.add p (revision msg) 8
    rw [loadU64_ok_iff,offset,PlaceTerms.atWord im _ (by omega)];exact ⟨rfl,rfl⟩

theorem witness (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (parent : BytesAt s m ma.data) (ml : ma.data.length = 1698)
    (h : LegacyUse.Inputs s first n q pid used xs legacy owner prior) :
    PageOrderRequest.witness p len m first n q pid used s = .ok out t ↔
      Format msg true ∧ Allowed ma msg xs legacy owner prior out ∧ t = s := by
  rw [PageOrderRequest.witness,bind_ok_iff]
  simp only [PlaceDecode.complete im size]
  by_cases fmt : Format msg true
  · obtain ⟨rev,value⟩ := words im fmt
    constructor
    · rintro ⟨_,_,⟨_,rfl,rfl⟩,step⟩
      rw [bind rev] at step
      simp only [beq_iff_eq] at step
      refine ⟨fmt,?_⟩
      unfold Allowed
      split
      · rename_i yes
        rw [ite_eq_left yes,bind value,LegacyUse.creation h parent ml] at step
        exact ⟨⟨step.1,step.2.1,step.2.2.1⟩,step.2.2.2⟩
      · rename_i no
        rw [ite_eq_right no,pure_ok_iff] at step
        exact ⟨step.1.symm ▸ h.tracked,step.2⟩
    · rintro ⟨_,ok,same⟩
      refine ⟨_,_,⟨fmt,rfl,rfl⟩,?_⟩
      rw [bind rev]
      simp only [beq_iff_eq]
      unfold Allowed at ok
      split at ok
      · rename_i yes
        rw [ite_eq_left yes,bind value,LegacyUse.creation h parent ml]
        exact ⟨ok.1,ok.2.1,ok.2.2,same⟩
      · rename_i no
        rw [ite_eq_right no,pure_ok_iff]
        exact ⟨LegacyUse.unique ok h.tracked,same⟩
  · simp only [fmt,false_and,exists_false]

end Program.PackedArguments
