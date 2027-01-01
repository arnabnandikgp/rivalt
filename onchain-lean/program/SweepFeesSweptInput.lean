import SweepFeesFunds

namespace Program.SweepFeesSweptInput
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
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet prior)
open SweepFeesPair (splitLen staged stagedLen)
open SweepFeesLedger (debitLive laneLive)

theorem lane (wide : 69 ≤ b.f.raw.data.length) :
    field (result b).f.raw 42 2 = field b.f.raw 42 2 := by
  have same : Wire.read (classified b) 42 2 = Wire.read b.f.raw.data 42 2 := by
    change Wire.read (put (staged b) 61 (encode 8 (fseq b+1))) 42 2 = _
    rw [disjointPut _ _ _ _ _ (by rw [width,stagedLen wide];omega) (.inl (by decide)),staged,
      disjointPut _ _ _ _ _ (by rw [splitLen wide];simp;omega) (.inl (by decide))]
    exact SweepFeesPair.other (by omega) _ _ _ (.inl (by decide))
  have len := laneLive wide
  have take (x : Bytes) (n : 44 ≤ x.length) :
      encode 2 (Wire.read x 42 2) = (x.drop 42).take 2 := by
    have k := (Output.recover ((x.drop 42).take 2)).2
    rw [show ((x.drop 42).take 2).length = 2 by simp;omega] at k
    exact k
  exact (take _ (by omega : 44 ≤ (classified b).length)).symm.trans
    ((congrArg (encode 2) same).trans (take _ (by omega)))

variable {base body : Bytes} {i k : Nat}

theorem balance {src : Ptr} (h : Prefix k s t p body i) (old : Source s src base)
    (off x : Nat) (wide : off+8 ≤ base.length) (value : Wire.read base off 8 = x)
    (space : 16+i+8 ≤ k := by decide) :
    ∃ z, (do storeU64 (p+16) (UInt64.ofNat i) (←loadU64 src (UInt64.ofNat off))) t = .ok () z ∧
      Prefix k s z p (body++encode 8 x) (i+8) := by
  have piece := old.part off 8 wide
  have len : ((base.drop off).take 8).length = 8 := by simp;omega
  have fit := piece.image.fits
  have same := EventBuffer.original h.frame _ piece.above (by omega)
  obtain ⟨z,op,step⟩ := constant h (t.readU64 (src+UInt64.ofNat off)) space
  rw [same,OwnerImage.read64 old.image off wide,value] at step
  exact ⟨z,op,step⟩

theorem sizes (head : header rt b) :
    69 ≤ (result b).f.raw.data.length ∧ 92 ≤ (result b).i.raw.data.length ∧
    (result b).v.raw.data.length = 165 ∧ (result b).w.raw.data.length = 165 := by
  obtain ⟨_,fw,iw,vw,ww⟩ := widths head
  refine ⟨?_,?_,?_,?_⟩
  · change 69 ≤ (classified b).length
    rw [laneLive fw];exact fw
  · change 92 ≤ (TopUpInsuranceRule.insurance b.ins (amount b)).length
    have h : 92 ≤ b.ins.ins.raw.data.length := iw
    rw [TopUpInsuranceRule.insurance,length64 _ _ _ (by rw [length64 _ _ _ (by omega)];omega),
      length64 _ _ _ (by omega)]
    exact h
  · exact (length64 b.v.raw.data 64 _ (by omega)).trans vw
  · exact (length64 b.w.raw.data 64 _ (by omega)).trans ww

structure Sources (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : Source s (keyPtr q.d) (asBytes b.d.raw.account.key)
  market : Source s (dataPtr q.m) b.m.raw.data
  fees : Source s (dataPtr q.f) (result b).f.raw.data
  insurance : Source s (dataPtr q.i) (result b).i.raw.data
  vault : Source s (keyPtr q.v) (asBytes b.v.raw.account.key)
  source : Source s (keyPtr q.w) (asBytes b.w.raw.account.key)
  before : Source s (dataPtr q.w) (result b).w.raw.data
  after : Source s (dataPtr q.v) (result b).v.raw.data

end Program.SweepFeesSweptInput
