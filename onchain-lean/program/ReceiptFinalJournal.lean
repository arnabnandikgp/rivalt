import ReceiptFinalRows
import ReceiptFinalCover
import FlatDefaultWriteWords

namespace Program.ReceiptFinalJournal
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
open WideValue (join)

def residue (j d : Ptr) : SolanaM Unit := do
  storeU64 j 132 d
  storeU64 j 140 0

def amend (j g n d : Ptr) : SolanaM Unit := do
  residue j d
  FlatDefault.plus (j+164) n 0
  FlatDefault.plus (j+180) (← loadU64 g 78) (← loadU64 g 86)
  FlatDefault.step j 196

theorem zero (x : Ptr) : join x 0 = x.toNat := by
  rw [join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero]

theorem updated (im : BytesAt s (dataPtr q.j) b.j.raw.data)
    (g : BytesAt s (dataPtr q.g) b.g.raw.data) (w : Width b) (sp : Space q b)
    (a : eligible b) (fit : fits b) :
    ∃ t, amend (dataPtr q.j) (dataPtr q.g) (amountWord b) (dustWord b) s = .ok () t ∧
      Chain s t (dataPtr q.j) b.j.raw.data (returned b).j.raw.data 204 := by
  have sz := w.j
  have gz := w.g
  have d : join (dustWord b) 0 = carry b := (zero _).trans (dust a)
  have n : join (amountWord b) 0 = refund b := (zero _).trans (one a)
  obtain ⟨u,h,first⟩ := FlatDefaultWriteWords.doubleAt (init im) 132 _ _ _ d (by omega)
  obtain ⟨v,c,nextOp⟩ := first.add 164 _ _ _ n (by omega) fit.2.2.1
  have gl := CreateStore.preserved nextOp.out g (by
    rw [nextOp.len]
    exact sp.apart 10 13 (by decide) (by decide) (by decide))
  have low : v.readU64 (dataPtr q.g+78) = word b.g.raw 78 := OwnerRead.wordAt gl 78 (by omega)
  have high : v.readU64 (dataPtr q.g+86) = word b.g.raw 86 := OwnerRead.wordAt gl 86 (by omega)
  have val : join (word b.g.raw 78) (word b.g.raw 86) = debt b.g :=
    FlatDefaultDebt.wide (a:=b.g.raw) gl 78 (by omega)
  obtain ⟨y,l,last⟩ := nextOp.add 180 _ _ _ val (by omega) fit.2.2.2
  obtain ⟨z,e,fin⟩ := last.bump 196 sz fit.2.1
  have write : residue (dataPtr q.j) (dustWord b) s = .ok () u := h
  refine ⟨z,?_,fin⟩
  rw [amend,bind write,show (164:Ptr) = UInt64.ofNat 164 by rfl,bind c,load,load,low,high,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,bind l]
  exact e

end Program.ReceiptFinalJournal
