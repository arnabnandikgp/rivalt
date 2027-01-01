import FirmDepthWrite

namespace Program.FirmCommit
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmBuild FirmReplace
open FirmDecode (fit readBounds)

structure Input (s : SvmState) (b p clk : Ptr) (book : Raw) (x : Bytes) (e : Env) : Prop where
  im : BytesAt s b book.data
  sz : book.data.length = 1750
  data : BytesAt s p x
  apart : b.toNat+1750 ≤ p.toNat
  below : clk.toNat+40 ≤ b.toNat
  slot : s.readU64 clk = e.slot
  time : s.readU64 (clk+32) = e.time
  old : FirmDecode.size (book.data.drop 187) ≤ 1563

theorem split (b p n clk low high : Ptr) : FirmInstall.commit b p n clk low high = (do
    let gen ← loadU64 b 106
    let seq ← loadU64 b 114
    SolanaM.require (gen != 0xffffffffffffffff && seq != 0xffffffffffffffff) 6010
    start b p gen seq
    FirmStamp.stamp b p clk low high
    FirmInstall.terms b p n) := by
  simp only [FirmInstall.commit,start,FirmStamp.stamp,GovernRole.assoc]

theorem run (h : Input s b p clk book x e) (pass : readBounds (x.drop 56) = some (lo,hi))
    (counters : room book false) :
    ∃ u, FirmInstall.commit b p (UInt64.ofNat (FirmDecode.size (x.drop 56))) clk
      (UInt64.ofNat lo) (UInt64.ofNat hi) s = .ok () u ∧
      Chunk s u b 1750 (FirmDepthWrite.before e book x lo hi) := by
  obtain ⟨dataFit,minSize,maxSize,valid⟩ := fit pass
  have wide : 83 ≤ x.length := by rw [List.length_drop] at dataFit;omega
  have limits : lo < 2^64 ∧ hi < 2^64 := by
    obtain ⟨_,bid,ask,_,_,range,rfl,rfl⟩ := FirmInterval.parts valid
    omega
  obtain ⟨t,v,beginWrite,stamp,header⟩ := FirmHeaderWrite.stored h.im h.sz h.data
    (by omega) h.apart counters h.below h.slot h.time limits.1 limits.2
  have pref := FirmHeaderWrite.length (e := e) (lo := lo) (hi := hi) h.sz (by omega : 56 ≤ x.length)
  have signed := header.keep h.data (.inl h.apart)
  have sub := FirmCounts.start signed wide
  have after : b.toNat+1750 ≤ (p+56).toNat := by
    have bound := h.data.fits
    have sep := h.apart
    have pos : (p+56).toNat = p.toNat+56 := u64_add_ofNat_toNat_noWrap (k := 56) (by omega)
    omega
  have earlier := h.old
  have low : FirmDecode.size ((FirmHeaderWrite.repr e book x lo hi).drop 187) ≤ 1563 := by
    rw [FirmHeaderWrite.repr,List.drop_left' pref];exact earlier
  obtain ⟨u,terms,new⟩ := FirmTermsWrite.stored header.write.data header.len sub dataFit maxSize low after
  rw [FirmHeaderWrite.repr,List.drop_left' pref,List.take_left' pref] at new
  have save := StoreImage.compose header.write new.write (header.len.trans new.len.symm)
  refine ⟨u,?_,new.len,save,new.level.trans header.level⟩
  have counter : SolanaM.require (word book 106 != 0xffffffffffffffff &&
      word book 114 != 0xffffffffffffffff) 6010 s = .ok () s := by
    apply (require_ok_iff ..).mpr
    simp only [FirmRule.room,Bool.and_eq_true,Bool.false_or,decide_eq_true_eq] at counters
    simp only [Bool.and_eq_true,FirmRule.counter]
    exact ⟨⟨counters.2,counters.1⟩,trivial⟩
  have gen : loadU64 b 106 s = .ok (word book 106) s := by
    exact congrArg (fun v => SvmStep.ok v s) (OwnerRead.wordAt h.im 106 (by rw [h.sz];decide))
  have seq : loadU64 b 114 s = .ok (word book 114) s := by
    exact congrArg (fun v => SvmStep.ok v s) (OwnerRead.wordAt h.im 114 (by rw [h.sz];decide))
  rw [split,MakerClock.bind gen,MakerClock.bind seq,MakerClock.bind counter,
    MakerClock.bind beginWrite,MakerClock.bind stamp]
  exact terms

end Program.FirmCommit
