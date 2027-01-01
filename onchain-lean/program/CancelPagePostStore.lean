import CancelPagePost
import CancelPagePostImage
import CancelMaskByte

namespace Program.CancelPagePostStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelPagePostImage (after closed)
open CancelPick (row)
open CancelPickRule (index small)
open CancelPickRow (record)
open IndividualRead (terms)
open PackedBytes (atOffset)
open PackedRule (offset)
open CollectSequence (bind)
variable {s t u : SvmState} {p id revision : Ptr} {page : Raw} {expired : Bool}

def tail (p : Ptr) (page : Raw) (id : Ptr) :=
  atOffset (row p id) (terms (record page id))

def store (p id endAt revision : Ptr) (expired : Bool) : SolanaM Unit := do
  CancelMask.clear p (id%16)
  CancelSave.save (row p id) endAt revision expired true

def maskedByte (s : SvmState) (p id z : Ptr) :=
  if z.toNat = p.toNat+107+index id/8 then CancelMaskByte.cleared (s.mem z) (index id%8)
  else s.mem z

structure Saved (s t : SvmState) (p : Ptr) (page : Raw) (id revision : Ptr) (expired : Bool) : Prop where
  image : BytesAt t p (after page id revision expired).data
  bytes : BytesAt t (row p id) (closed page id revision expired).data
  outside : ∀ z : Ptr, ¬inSpanNat (row p id) 390 z → t.mem z = maskedByte s p id z
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp

theorem address (p id : Ptr) : row p id = p+UInt64.ofNat (offset (index id)) :=
  PackedBytes.base p (id%16)

theorem pos (fit : p.toNat+6349 ≤ 2^64) (id : Ptr) :
    (row p id).toNat = p.toNat+offset (index id) := by
  rw [address,u64_add_ofNat_toNat_noWrap (by have := small id;unfold offset;omega)]

theorem run (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (loaded : CancelPickResult.Loaded s p page id) (revision : Ptr) (expired : Bool) :
    ∃ t, store p id (tail p page id) revision expired s = .ok () t ∧
      Saved s t p page id revision expired := by
  have fit := im.fits
  rw [len] at fit
  obtain ⟨u,clear⟩ : ∃ u, CancelMask.clear p (id%16) s = .ok () u :=
    ⟨_,CancelMaskResult.run ..⟩
  have mask := CancelMaskResult.stored (by omega) (small id) clear
  have marked := CancelMaskResult.updated im (by omega) clear
  have old : BytesAt u (row p id) (record page id).data := by
    refine ⟨loaded.image.fits,?_⟩
    intro j hj
    have endAt := loaded.image.fits
    have base := pos fit id
    have start : 109 ≤ offset (index id) := Nat.le_add_right ..
    have loc : (row p id+UInt64.ofNat j).toNat = (row p id).toNat+j :=
      u64_add_ofNat_toNat_noWrap (by omega)
    rw [mask.keep _ (.inr (by omega)),loaded.image.data]
  obtain ⟨t,save,chunk⟩ := CancelImage.saved old loaded.size (IndividualRead.room loaded.codec)
    revision expired true
  have posted : StoreImage.Updated u t (row p id) (closed page id revision expired).data :=
    chunk.write
  have size : (closed page id revision expired).data.length = 390 := chunk.len
  refine ⟨t,by rw [store,bind clear];exact save,?_,posted.data,?_,
    posted.quiet.trans mask.trace,chunk.level.trans mask.level⟩
  · rw [address] at posted
    have width : (CancelMaskResult.image page.data (id%16)).length = 6349 :=
      CancelPagePostImage.size len id
    exact (StoreImage.put marked.data (offset (index id)) _ (by
        have := small id
        rw [size,width]
        unfold offset;omega) (by rw [size];decide)
        posted.data.data posted.frame posted.quiet).data
  · intro z no
    exact (chunk.frame z no).trans (CancelMaskByte.rust (by omega) (small id) clear z)

end Program.CancelPagePostStore
