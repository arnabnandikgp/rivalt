import ReceiptFinalCover
import FlatDefaultWriteWords

namespace Program.ReceiptFinalWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalHistorical
open ReceiptFinalData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open ReceiptFinalFields (Field piece)
open ReceiptFinalReserve (funds claimsChecked)
open SweepFeesEligible (load requireStep)
open LaneEndSigns (wordNat)

open ReceiptFinalOffer (amountWord dustWord release one dust encoded finish)
open ReceiptFinalSpace (Space)
open SweepFeesMath (plus minus)

open FlatDefaultChain (init Chain)
open CollectSequence (bind)
open StoreImage (Updated)

def credit (p n : Ptr) : SolanaM Unit := do
  storeU64 p 76 ((← loadU64 p 76)+n)
  FlatDefault.step p 84

def debit (p n : Ptr) : SolanaM Unit := do
  storeU64 p 60 ((← loadU64 p 60)-n)
  FlatDefault.step p 68

def latch (p : Ptr) : SolanaM Unit := do
  storeU8 p 94 1
  FlatDefault.step p 95

theorem credited (im : BytesAt s p b.i.raw.data) (w : Width b) (a : eligible b)
    (ok : trusted b) (fit : fits b) :
    ∃ t, credit p (amountWord b) s = .ok () t ∧
      Chain s t p b.i.raw.data (returned b).i.raw.data 92 := by
  have hi := Nat.lt_of_le_of_lt ok.2.1 (by decide : cap < 2^64)
  have sz := w.i
  have read : s.readU64 (p+76) = word b.i.raw 76 := OwnerRead.wordAt im 76 (by omega)
  have val : (word b.i.raw 76 + amountWord b).toNat = funded b + refund b := by
    rw [plus (by rw [wordNat,one a];exact hi),one a,wordNat]
  obtain ⟨u,c,h⟩ := (init im).word 76 _ _ val (by omega)
  obtain ⟨t,d,last⟩ := h.bump 84 sz fit.1
  refine ⟨t,?_,last⟩
  rw [credit,load,read,show (76:Ptr) = UInt64.ofNat 76 by rfl,bind c]
  exact d

theorem debited (im : BytesAt s p b.l.raw.data) (w : Width b) (a : eligible b)
    (ok : room b) :
    ∃ t, debit p (amountWord b) s = .ok () t ∧
      Chain s t p b.l.raw.data (result b).l.raw.data 76 := by
  have sz := w.l
  have read : s.readU64 (p+60) = word b.l.raw 60 := OwnerRead.wordAt im 60 (by omega)
  have val : (word b.l.raw 60 - amountWord b).toNat = settled b - refund b := by
    rw [minus (by rw [wordNat,one a];exact ok.1),one a,wordNat]
  obtain ⟨u,c,h⟩ := (init im).word 60 _ _ val (by omega)
  obtain ⟨t,d,last⟩ := h.bump 68 sz ok.2.2.1
  refine ⟨t,?_,last⟩
  rw [debit,load,read,show (60:Ptr) = UInt64.ofNat 60 by rfl,bind c]
  exact d

theorem increased (im : BytesAt s p b.pool.raw.data) (w : Width b) (a : eligible b) (ok : room b) :
    ∃ t, FlatDefault.available p (release b).lo (release b).hi s = .ok () t ∧
      Chain s t p b.pool.raw.data (result b).pool.raw.data 88 := by
  have sz := w.pool
  have fit := Nat.lt_of_le_of_lt ok.2.1 (by decide : cap*scale < 2^128)
  obtain ⟨u,c,h⟩ := (init im).add 48 _ _ _ (encoded a) (by omega) fit
  obtain ⟨t,d,last⟩ := h.bump 80 sz ok.2.2.2.1
  refine ⟨t,?_,last⟩
  rw [FlatDefault.available,show (48:Ptr) = UInt64.ofNat 48 by rfl,bind c]
  exact d

theorem terminal (im : BytesAt s p b.g.raw.data) (w : Width b) (ok : room b) :
    ∃ t, latch p s = .ok () t ∧ Chain s t p b.g.raw.data (result b).g.raw.data 103 := by
  have sz := w.g
  have bit : Chain s (s.writeU8 (p+94) 1) p b.g.raw.data (put b.g.raw.data 94 [1]) 95 :=
    (init im).next (i:=94) (size0:=1) (n0:=1) (by omega) (by decide)
      (StoreImage.byte im 94 1 (by omega)) rfl
  obtain ⟨t,c,out⟩ := bit.bump 95 sz ok.2.2.2.2
  refine ⟨t,?_,out⟩
  rw [latch,bind (show storeU8 p 94 1 s = .ok () (s.writeU8 (p+94) 1) by rfl)]
  exact c

end Program.ReceiptFinalWrites
