import LaneStartSearch

namespace Program.LaneStartPublishedData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck LaneStartWire
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {r k ip b a pid n disc : Ptr} {reg market pos book price : Raw}
    {find : Find} {id : Key}

open LaneStartSearch LaneStartPublished
open LaneEndSigns (wordNat)
variable {buf : Ptr}

def bookFields (r k ip b buf : Ptr) : SolanaM Unit := do
  let x := dataPtr r
  let y := dataPtr b
  requireKeyEq (buf+56) (keyPtr b) 6014
  SolanaM.require ((← loadU8 y 9) == (← loadU8 buf 88) && (← loadU32 y 138) == (← loadU32 x 10)) 6014
  requireKeyEq (y+10) (x+46) 6014
  requireKeyEq (y+42) (x+14) 6014
  requireKeyEq (y+74) (keyPtr k) 6014
  requireKeyEq (y+106) (keyPtr ip) 6014

def priceFields (b a buf : Ptr) : SolanaM Unit := do
  let x := dataPtr a
  requireKeyEq (buf+40) (keyPtr a) 6014
  requireKeyEq (x+10) (keyPtr b) 6014
  SolanaM.require ((← loadU8 x 9) == (← loadU8 buf 72) && (← loadU64 x 50) > 0 &&
    (← loadU64 x 42) == (← loadU64 (dataPtr b) 182)) 6014

def Book (r k pos book : Raw) :=
  key book 10 = key r 46 ∧ key book 42 = key r 14 ∧ key book 74 = k.account.key ∧
  key book 106 = pos.account.key ∧ read book.data 138 4 = read r.data 10 4

def Price (book price : Raw) :=
  key price 10 = book.account.key ∧ 0 < read price.data 50 8 ∧
  read price.data 42 8 = read book.data 182 8

theorem priceData (hb : MakerHeader.Image s b book) (ha : MakerHeader.Image s a price)
    (ls : book.data.length = 619) (ps : price.data.length = 82)
    (fit : (buf+40).toNat+32 ≤ 2^64) (t : SvmState) :
    priceFields b a buf s = .ok () t ↔
    ((BankWire.identity (readPubkey s (buf+40)),s.readU8 (buf+72)) = (price.account.key,byte price 9) ∧
      Price book price) ∧ t = s := by
  have dest := LaneEndFind.keyAt (u:=s) fit rfl
  have link : AccountImage.KeyAt s (dataPtr a+10) (key price 10) := AccountImage.asKey ha.bytes 10 (by omega)
  have stored : s.mem (dataPtr a+9) = byte price 9 := AccountImage.asByte ha.bytes 9 (by omega)
  have seq : s.readU64 (dataPtr a+50) > 0 ↔ 0 < read price.data 50 8 := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,(show s.readU64 (dataPtr a+50) = word price 50 from OwnerRead.wordAt ha.bytes 50 (by omega)),wordNat]
  have epochs : s.readU64 (dataPtr a+42) = s.readU64 (dataPtr b+182) ↔
      read price.data 42 8 = read book.data 182 8 := by
    rw [← UInt64.toNat_inj,(show s.readU64 (dataPtr a+42) = word price 42 from OwnerRead.wordAt ha.bytes 42 (by omega)),
      (show s.readU64 (dataPtr b+182) = word book 182 from OwnerRead.wordAt hb.bytes 182 (by omega)),wordNat,wordNat]
  simp [priceFields,Price,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq dest ha.info.address.bytes.data,AccountImage.keyEq link hb.info.address.bytes.data,
    and_assoc,stored,seq,epochs,SvmState.readU8]
  grind

theorem bookData (hr : MakerHeader.Image s r reg) (hb : MakerHeader.Image s b book)
    (hk : Address.Stored s (keyPtr k) market.account.key)
    (hi : Address.Stored s (keyPtr ip) pos.account.key)
    (rs : reg.data.length = 215) (ls : book.data.length = 619)
    (fit : (buf+56).toNat+32 ≤ 2^64) (t : SvmState) :
    bookFields r k ip b buf s = .ok () t ↔
    ((BankWire.identity (readPubkey s (buf+56)),s.readU8 (buf+88)) = (book.account.key,byte book 9) ∧
      Book reg market pos book) ∧ t = s := by
  have dest := LaneEndFind.keyAt (u:=s) fit rfl
  have owner : AccountImage.KeyAt s (dataPtr b+10) (key book 10) := AccountImage.asKey hb.bytes 10 (by omega)
  have who : AccountImage.KeyAt s (dataPtr r+46) (key reg 46) := AccountImage.asKey hr.bytes 46 (by omega)
  have dom : AccountImage.KeyAt s (dataPtr b+42) (key book 42) := AccountImage.asKey hb.bytes 42 (by omega)
  have asset : AccountImage.KeyAt s (dataPtr r+14) (key reg 14) := AccountImage.asKey hr.bytes 14 (by omega)
  have venue : AccountImage.KeyAt s (dataPtr b+74) (key book 74) := AccountImage.asKey hb.bytes 74 (by omega)
  have capital : AccountImage.KeyAt s (dataPtr b+106) (key book 106) :=
    AccountImage.asKey hb.bytes 106 (by omega)
  have stored : s.mem (dataPtr b+9) = byte book 9 := AccountImage.asByte hb.bytes 9 (by omega)
  have idMatch : s.readU32 (dataPtr b+138) = s.readU32 (dataPtr r+10) ↔
      read book.data 138 4 = read reg.data 10 4 := by
    have l : (s.readU32 (dataPtr b+138)).toNat = read book.data 138 4 := read32 hb.bytes 138 (by omega)
    have d : (s.readU32 (dataPtr r+10)).toNat = read reg.data 10 4 := read32 hr.bytes 10 (by omega)
    rw [← UInt32.toNat_inj,l,d]
  simp [bookFields,Book,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq dest hb.info.address.bytes.data,AccountImage.keyEq owner who,
    AccountImage.keyEq dom asset,AccountImage.keyEq venue hk.bytes.data,
    and_assoc,stored,idMatch,SvmState.readU8]
  have linked := AccountImage.keyEq capital hi.bytes.data
  grind

end Program.LaneStartPublishedData
