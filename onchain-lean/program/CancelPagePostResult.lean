import CancelPagePostStore

namespace Program.CancelPagePostResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelPagePostImage (after closed Layout)
open CancelPagePostStore (store maskedByte tail)
open CancelPick (row)
open CancelPickRule (index small)
open CancelPickRow (record)
open IndividualRead (terms)
open PackedBytes (atOffset)
open PackedRule (offset)
open CollectSequence (bind)
variable {s t u v : SvmState} {p id revision total endAt : Ptr} {page : Raw} {expired : Bool}

def event (page : Raw) (id revision total : Ptr) (expired : Bool) :=
  RestingPayload.payload (closed page id revision expired).data (terms (record page id)) total

structure Posted (s t : SvmState) (p : Ptr) (page : Raw) (id revision total : Ptr)
    (expired : Bool) : Prop where
  layout : Layout page (after page id revision expired) id revision expired
  changed : CancelFinal.Changed (record page id) (closed page id revision expired) revision expired
  image : BytesAt t p (after page id revision expired).data
  bytes : BytesAt t (row p id) (closed page id revision expired).data
  signed : word (closed page id revision expired) 42 = id
  cleared : RestingBalance.held (closed page id revision expired) (terms (record page id)) = 0
  terminal : CancelFunds.active (tail p page id) t = .err 6025 t
  outside : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → ¬inSpanNat (row p id) 390 z →
    t.mem z = maskedByte s p id z
  trace : traceOf t = traceOf (OwnerTriple.logged s [event page id revision total expired])

theorem split (p id endAt revision total : Ptr) (expired : Bool) :
    CancelPagePost.write p id endAt revision total expired =
      (store p id endAt revision expired >>= fun _ => RestingSignal.emit (row p id) endAt total) := by
  simp only [CancelPagePost.write,store,CancelSave.signal,GovernRole.assoc]

theorem write (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (loaded : CancelPickResult.Loaded s p page id) (above : s.stackSp.toNat ≤ p.toNat)
    (room : 232 ≤ s.stackSp.toNat) (revision total : Ptr) (expired : Bool) :
    ∃ t, CancelPagePost.write p id (tail p page id) revision total expired s = .ok () t ∧
      Posted s t p page id revision total expired := by
  obtain ⟨u,save,h⟩ := CancelPagePostStore.run im len loaded revision expired
  have fit := im.fits
  rw [len] at fit
  have high : u.stackSp.toNat ≤ (row p id).toNat := by
    rw [h.level,CancelPagePostStore.pos fit];omega
  have changed : CancelFinal.Changed (record page id) (closed page id revision expired)
      revision expired := CancelFinal.change loaded.size loaded.codec revision expired true
  have src : FundBuffer.Source u (row p id) (closed page id revision expired).data :=
    ⟨h.bytes,high⟩
  obtain ⟨t,emit,logged⟩ := RestingEmitted.receipt (j:=terms (record page id)) src
    (by rw [changed.length];decide) (by rw [changed.length];exact IndividualRead.room loaded.codec)
    (by rw [h.level];exact room) total
  have bytes : BytesAt t (row p id) (closed page id revision expired).data := by
    refine ⟨h.bytes.fits,?_⟩
    intro j hj
    have := h.bytes.fits
    rw [logged.keep _ (by rw [u64_add_ofNat_toNat_noWrap (by omega)];omega),h.bytes.data]
  refine ⟨t,by rw [split,bind save];exact emit,CancelPagePostImage.layout len changed,changed,
    ⟨h.image.fits,?_⟩,bytes,?_,?_,?_,?_,logged.trace.trans (OwnerEmit.loggedTrace _ h.trace)⟩
  · intro j hj
    have := h.image.fits
    rw [logged.keep _ (by rw [h.level,u64_add_ofNat_toNat_noWrap (by omega)];omega),h.image.data]
  · have first : 201 ≤ terms (record page id) := Nat.le_add_right ..
    rw [word,CancelFields.keep _ _ changed.head (by omega)]
    exact loaded.signed
  · rw [← changed.offset]
    exact (CancelFinal.noHold changed).1
  · rw [tail,← changed.offset]
    exact CancelFinal.cannotRepeat changed loaded.codec bytes
  · intro z hi away
    exact (logged.keep z (by rw [h.level];exact hi)).trans (h.outside z away)

end Program.CancelPagePostResult
