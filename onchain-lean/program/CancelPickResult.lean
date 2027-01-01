import CancelPickRow

namespace Program.CancelPickResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open PackedRule (offset codec terms orderId belongs)
open PackedChoice (Current)
open OrderRule (Active)
open CancelPick (select row)
variable {s t : SvmState} {p id out : Ptr} {page : Raw}

open CancelPickRule (index small Selected)

open CancelPickRow (record)
open IndividualRead (Codec)
/-- Project the selected slot for the shared cancellation path. The
page header itself is authenticated by the caller. This result binds
the embedded margin, financial identity, version, bump and order ID
without claiming the order is still live. -/
structure Loaded (s : SvmState) (p : Ptr) (page : Raw) (id : Ptr) : Prop where
  selected : Selected page id
  image : BytesAt s (row p id) (record page id).data
  size : (record page id).data.length = 390
  codec : Codec (record page id)
  room : IndividualRead.terms (record page id)+57 ≤ (record page id).data.length
  margin : key (record page id) 10 = key page 10
  financial : key (record page id) 50 = key page 42
  version : byte (record page id) 8 = 7
  bump : byte (record page id) 9 = byte page 9
  signed : word (record page id) 42 = id
  status : let flag := byte (record page id) (IndividualRead.terms (record page id)+56)
           1 ≤ flag ∧ flag ≤ 4 ∧ (flag == 1) = (Active page).testBit (index id)

theorem loaded (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (ok : Selected page id) : Loaded s p page id := by
  have size := CancelPickRow.size len id
  have codec := CancelPickRow.format ok
  obtain ⟨margin,financial,version,bump,_⟩ := ok.identity
  refine ⟨ok,CancelPickRow.image im len id,size,codec,?_,?_,?_,?_,?_,?_,?_⟩
  · rw [size];exact IndividualRead.room codec
  · rw [CancelPickRow.keyAt _ (by decide)];exact margin
  · rw [CancelPickRow.keyAt _ (by decide)];exact financial
  · rw [CancelPickRow.byteAt _ (by decide)];exact version
  · rw [CancelPickRow.byteAt _ (by decide)];exact bump
  · rw [word,CancelPickRow.slice _ _ (by decide)];exact ok.same
  · rw [CancelPickRow.status ok];exact ok.current

theorem complete (im : BytesAt s p page.data) (len : page.data.length = 6349) :
    select p id s = .ok out t ↔ Selected page id ∧
      out = atOffset (row p id) (IndividualRead.terms (record page id)) ∧ t = s := by
  rw [CancelPickRow.address,CancelPickRule.complete im len]

theorem read (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (ok : select p id s = .ok out t) :
    Loaded s p page id ∧ out = atOffset (row p id) (IndividualRead.terms (record page id)) ∧
      t = s := by
  obtain ⟨hit,rest⟩ := (complete im len).mp ok
  exact ⟨loaded im len hit,rest⟩

theorem terminal (h : Loaded s p page id)
    (off : (Active page).testBit (index id) = false) :
    byte (record page id) (IndividualRead.terms (record page id)+56) ≠ 1 := by
  intro live
  have flag := h.status.2.2
  rw [live,off] at flag
  contradiction

end Program.CancelPickResult
