import CancelCrossPostResult

namespace Program.CancelCrossPostRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossResult (allowed written)
variable {s t u : SvmState} {m r p q held total revision code : Ptr}
    {ma rec old : Raw} {i : Nat} {expired done : Bool}
open CancelCrossPostInput (Input)
open CancelCrossPost (write)
open CancelSave (signal)
open CollectSequence (bind refused)

/-- Of the 390 bytes only the revision, remaining quantity, remaining
risk and fee, and the status can change. Individual orders do not pad. -/
def Outside (q z : Ptr) :=
  (z.toNat < q.toNat+8 ∨ q.toNat+16 ≤ z.toNat) ∧
    (z.toNat < q.toNat+32 ∨ q.toNat+57 ≤ z.toNat)

theorem frame (fit : q.toNat+57 ≤ 2^64) (s : SvmState) (revision : Ptr) (expired : Bool)
    (z : Ptr) (away : Outside q z) :
    (CancelStores.state s q revision expired).mem z = s.mem z := by
  have a : (q+8).toNat = q.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have b : (q+32).toNat = q.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have c : (q+40).toNat = q.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have d : (q+48).toNat = q.toNat+48 := u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have e : (q+56).toNat = q.toNat+56 := u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  unfold Outside at away
  dsimp only [CancelStores.state]
  rw [MemBytes.writeU8_mem_outside _ _ _ _ (by rintro rfl;omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem save (s : SvmState) (p q revision : Ptr) (expired : Bool) :
    CancelSave.save p q revision expired false s = .ok () (CancelStores.state s q revision expired) :=
  rfl

theorem kept (im : BytesAt u p old.data) (len : old.data.length = 390)
    (codec : Codec old) (above : u.stackSp.toNat ≤ p.toNat) (room : 232 ≤ u.stackSp.toNat)
    (offset : q = atOffset p (terms old))
    (ok : signal p q revision total expired false u = .ok () t)
    (z : Ptr) (high : u.stackSp.toNat ≤ z.toNat) (away : Outside q z) :
    t.mem z = u.mem z := by
  subst q
  have bound := IndividualRead.room codec
  have fit := im.fits
  rw [len] at fit
  have stored := CancelStores.stored im (j:=terms old) (by rw [len];exact bound) revision expired
  have src : FundBuffer.Source (CancelStores.state u (atOffset p (terms old)) revision expired)
      p (CancelStores.image old.data (terms old) revision expired) := ⟨stored.write.data,above⟩
  obtain ⟨v,op,event⟩ := RestingEmitted.receipt (j:=terms old) src
    (by rw [stored.len,len];decide) (by rw [stored.len,len];exact bound) room total
  rw [signal,bind (save ..)] at ok
  unfold atOffset at ok op
  rw [op] at ok
  cases ok
  rw [event.2 z high]
  exact frame (by rw [atOffset,u64_add_ofNat_toNat_noWrap (by omega)];omega) u revision expired z away

end Program.CancelCrossPostRow
