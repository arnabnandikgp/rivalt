import SweepFeesClassify
import CollectLogLevel

namespace Program.SweepFeesBuffer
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

variable {body fields : Bytes} {i k : Nat}

theorem constant (h : Prefix k s t p body i) (x : Ptr) (space : 16+i+8 ≤ k := by decide) :
    ∃ z, storeU64 (p+16) (UInt64.ofNat i) x t = .ok () z ∧
      Prefix k s z p (body++encode 8 x.toNat) (i+8) :=
  ⟨_,rfl,EventBuffer.wide h.frame _ x h.atEnd (by rw [h.length];exact space),
   by rw [List.length_append,h.length,width,Nat.add_assoc]⟩

theorem octet (h : Prefix k s t p body i) (x : UInt8) (space : 16+i+1 ≤ k := by decide) :
    ∃ z, storeU8 (p+16) (UInt64.ofNat i) x t = .ok () z ∧
      Prefix k s z p (body++[x]) (i+1) :=
  ⟨_,rfl,EventBuffer.single h.frame _ x h.atEnd (by rw [h.length];exact space),
   by rw [List.length_append,h.length,Nat.add_assoc];rfl⟩

theorem prior (h : Prefix k s t p body i) {src : Ptr} {r : Raw}
    (old : Source s src r.data) (wide : 69 ≤ r.data.length) :
    t.mem (src+60) = byte r 60 := by
  have piece := old.part 60 1 (by omega)
  exact (h.frame.keeps _ piece.above).trans (AccountImage.asByte old.image 60 (by omega))

theorem headerDepth {sz : Ptr} (h : FundBuffer.header sz len tag s = .ok p t)
    (aligned : ((sz+7) &&& 0xfffffffffffffff8) = sz := by decide) :
    t.stackSp = s.stackSp-sz := by
  simp only [FundBuffer.header,Owner.seed,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
    storeU64,rawStoreU64,storeU8,rawStoreU8,Pure.pure,SolanaM.pure,aligned] at h
  cases h
  rfl

end Program.SweepFeesBuffer
