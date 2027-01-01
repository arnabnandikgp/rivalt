import SweepFeesWrite

namespace Program.SweepFeesPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open SweepFeesPair (pair sizeOfPair readPair other transferred transferredLen staged stagedLen
  splitLen stagedSeq transferSeq)
open SweepFeesWrite (moved book bump bumpOut moveLedger moveLane advance updated)
open SweepFeesFold (qty quantity)
open OwnerDual (Both leftStep rightStep)
open CollectSequence (bind)
open SweepFeesEligible (readByte load)
open FundSpec (Spec)
variable {a f : Ptr}

def advanceBoth (a f : Ptr) : SolanaM Unit := do
  bump a 68
  bump f 61

def next (s : SvmState) (a f : Ptr) (b : Bundle) :=
  book (moved s a b) f b

theorem step (im : Both s s a f b.l.raw.data b.f.raw.data) (lw : 76 ≤ b.l.raw.data.length)
    (fw : 69 ≤ b.f.raw.data.length) (ok : accounting b) :
    SweepFees.post a f (qty b) (amount b) s = advanceBoth a f (next s a f b) ∧
    Both s (next s a f b) a f (transferred b) (staged b) := by
  have l := leftStep im (moveLedger im.left lw ok) (transferredLen lw)
  have all := rightStep l (moveLane l.right fw ok) (stagedLen fw)
  have c : s.mem (f+60) = byte b.f.raw 60 := AccountImage.asByte im.right 60 (by omega)
  have d : s.readU64 (a+44) = word b.l.raw 44 := OwnerRead.wordAt im.left 44 (by omega)
  let act := word b.l.raw 44-qty b
  let t := s.writeU64 (a+44) act
  have w1 : storeU64 a 44 act s = .ok () t := rfl
  have w2 : storeU64 a 52 (word b.l.raw 52+qty b-amount b) t = .ok () (moved s a b) := rfl
  have p : t.readU64 (a+52) = word b.l.raw 52 :=
    CashBump.unchanged (i:=44) (j:=52) (StoreImage.word im.left 44 act (by omega)).data
      (by omega) (by omega) (by decide)
  have lane : (moved s a b).readU64 (f+44) = word b.f.raw 44 := OwnerRead.wordAt l.right 44 (by omega)
  refine ⟨?_,all⟩
  rw [SweepFees.post,readByte,c,load,d,bind w1,load,p,bind w2,load,lane]
  rfl

theorem one {base : Bytes} {i j : Nat} (im : BytesAt s a base) (fit : i+8 ≤ base.length)
    (eq : Wire.read base i 8 = j) :
    Spec s (bump a i) (j+1 < 2^64) (fun t => t = bumpOut s a i j) := by
  have op := advance im fit eq
  constructor
  · intro ok
    exact ⟨_,op.trans (ite_eq_left ok)⟩
  · intro u run
    rw [op] at run
    split at run
    · rename_i h
      cases run
      exact ⟨h,rfl⟩
    · contradiction

structure Posted (s t : SvmState) (a f : Ptr) (b : Bundle) : Prop
    extends Both s t a f (debit b) (classified b) where
  level : t.stackSp = s.stackSp

theorem posted (im : Both s s a f b.l.raw.data b.f.raw.data) (lw : 76 ≤ b.l.raw.data.length)
    (fw : 69 ≤ b.f.raw.data.length) (ok : accounting b) :
    Spec s (SweepFees.post a f (qty b) (amount b)) (lseq b+1 < 2^64 ∧ fseq b+1 < 2^64)
      (fun t => Posted s t a f b) := by
  obtain ⟨op,changed⟩ := step im lw fw ok
  have bound : 68+8 ≤ (transferred b).length := by rw [transferredLen lw];omega
  have fee : 61+8 ≤ (staged b).length := by rw [stagedLen fw];omega
  suffices h : Spec (next s a f b) (advanceBoth a f) (lseq b+1 < 2^64 ∧ fseq b+1 < 2^64)
      (fun t => Posted s t a f b) by
    exact ⟨fun yes => by rw [op];exact h.complete yes,
      fun run => h.committed (op.symm.trans run)⟩
  apply (one changed.left bound (transferSeq lw)).seq
  rintro _ fit rfl
  have len : (debit b).length = (transferred b).length :=
    (SweepFeesLedger.debitLive lw).trans (transferredLen lw).symm
  have l := leftStep changed (updated changed.left bound fit) len
  apply (one l.right fee (stagedSeq fw)).map Iff.rfl
  rintro _ fit' rfl
  have len' : (classified b).length = (staged b).length :=
    (SweepFeesLedger.laneLive fw).trans (stagedLen fw).symm
  exact ⟨rightStep l (updated l.right fee fit') len',rfl⟩

end Program.SweepFeesPost
