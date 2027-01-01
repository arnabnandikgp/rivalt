import FirmLive

namespace Program.FirmAfterScan
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmDecode (readBounds)
open MakerClock (ptr start stamp)
variable {expected len : Ptr}

open FirmLive
open FirmReplace (allowed image)
open FirmStructural (suffix)
open GovernInput (Frame)

structure Input (s : SvmState) (b p : Ptr) (book : Raw) (x : Bytes) (e : Env) : Prop where
  im : BytesAt s b book.data
  sz : book.data.length = 1750
  data : BytesAt s p x
  apart : b.toNat+1750 ≤ p.toNat
  below : s.stackSp.toNat ≤ b.toNat
  clock : FirmTime.Clock s e
  old : FirmDecode.size (book.data.drop 187) ≤ 1563

variable (h : Input s b p book x e)
include h

theorem clock :
    FirmCommit.Input (stamp s) b p (ptr s) book x e ∧
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 := by
  obtain ⟨call,fr,v⟩ := FirmTime.clockFrame e h.clock
  have level : (ptr s).toNat+40 = s.stackSp.toNat := by
    have room := h.clock.room
    unfold ptr
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega
  have ap := h.apart
  have low := h.below
  have tm : (stamp s).readU64 (ptr s+32) = e.time := by
    have same := congrArg (BitVec.ofInt 64) v.now
    simp only [BitVec.ofInt_toInt] at same
    exact UInt64.toBitVec_inj.mp same
  exact ⟨⟨OwnerScratch.keepInput h.im low (GovernInput.below fr),h.sz,
    OwnerScratch.keepInput h.data (by omega) (GovernInput.below fr),ap,by omega,
    UInt64.toNat_inj.mp v.slot,tm,h.old⟩,call,fr⟩

theorem outcome (pass : readBounds (x.drop 56) = some (lo,hi)) :
    let action := suffix b p (UInt64.ofNat (56+FirmDecode.size (x.drop 56))) expected depth
      (UInt64.ofNat lo) (UInt64.ofNat hi) s
    (allowed e book x expected lo hi = true ∧
      ∃ t, action = .ok () t ∧ Chunk (stamp s) t b 1750 (image e book x depth lo hi).data) ∨
    (allowed e book x expected lo hi = false ∧
      action = .err (if live e book x expected lo hi then 6010 else 6014) (stamp s)) := by
  obtain ⟨post,call,_⟩ := clock h
  obtain ⟨fit,sz,_,valid⟩ := FirmDecode.fit pass
  obtain ⟨_,bid,ask,_,_,roomEq,rfl,rfl⟩ := FirmInterval.parts valid
  have wide : 56 ≤ x.length := by rw [List.length_drop] at fit;omega
  dsimp only
  rw [permission h.old,suffix]
  have tested := FirmLive.check (expected := expected) (lo := bid+1) (hi := 1000000000-ask)
    post call wide (by omega) (by omega)
  cases l : live e book x expected (bid+1) (1000000000-ask)
  · rw [l,ite_eq_right (by decide)] at tested
    refine .inr ⟨rfl,?_⟩
    simp only [Bind.bind,SolanaM.bind,tested,Bool.false_eq_true,ite_false]
  rw [l,ite_eq_left rfl] at tested
  cases counters : room book false
  · have er := overflow post (by simp [counters])
    rw [er] at tested
    refine .inr ⟨rfl,?_⟩
    simp only [Bind.bind,SolanaM.bind,tested,ite_true]
  obtain ⟨t,commit,effect⟩ := FirmCommit.run post pass counters
  refine .inl ⟨rfl,_,?_,FirmDepthWrite.write effect h.sz wide depth⟩
  rw [MakerClock.bind (tested.trans commit)]
  rfl

end Program.FirmAfterScan
