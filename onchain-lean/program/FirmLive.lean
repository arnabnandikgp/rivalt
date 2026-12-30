import FirmCommit

namespace Program.FirmLive
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmDecode (readBounds)
open MakerClock (ptr start stamp)
variable {expected len : Ptr}

def live (e : Env) (book : Raw) (x : Bytes) (expected : Ptr) (lo hi : Nat) :=
  word book 114 == expected && lo ≤ (value x 32).toNat && (value x 32).toNat ≤ hi &&
    e.slot < value x 40 && e.time.toBitVec.toInt < (value x 48).toBitVec.toInt

theorem permission (old : FirmDecode.size (book.data.drop 187) ≤ 1563) :
    FirmReplace.allowed e book x expected lo hi =
      (live e book x expected lo hi && room book false) := by
  simp only [FirmReplace.allowed,live,old,decide_true,Bool.and_true]

theorem overflow (h : FirmCommit.Input s b p clk book x e)
    (bad : room book false ≠ true) (n low high : Ptr) :
    FirmInstall.commit b p n clk low high s = .err 6010 s := by
  have gen : loadU64 b 106 s = .ok (word book 106) s :=
    congrArg (fun v => SvmStep.ok v s) (OwnerRead.wordAt h.im 106 (by rw [h.sz];decide))
  have seq : loadU64 b 114 s = .ok (word book 114) s :=
    congrArg (fun v => SvmStep.ok v s) (OwnerRead.wordAt h.im 114 (by rw [h.sz];decide))
  rw [FirmCommit.split,MakerClock.bind gen,MakerClock.bind seq,FirmLengths.testThen]
  have no : ¬((word book 106 != 0xffffffffffffffff && word book 114 != 0xffffffffffffffff) = true) := by
    simp only [Bool.and_eq_true,FirmRule.counter]
    simp only [ne_eq,room,Bool.and_eq_true,Bool.false_or,decide_eq_true_eq] at bad
    exact fun good => bad ⟨good.2,good.1⟩
  rw [ite_eq_right no]

theorem check (h : FirmCommit.Input (stamp s) b p (ptr s) book x e)
    (clkOk : getClock (ptr s) (start s) = .ok 0 (stamp s))
    (wide : 56 ≤ x.length) (lower : lo < 2^64) (upper : hi < 2^64) :
    FirmInstall.finish b p (UInt64.ofNat (56+FirmDecode.size (x.drop 56))) expected
      (UInt64.ofNat lo) (UInt64.ofNat hi) s =
    if live e book x expected lo hi then
      FirmInstall.commit b p (UInt64.ofNat (FirmDecode.size (x.drop 56))) (ptr s)
        (UInt64.ofNat lo) (UInt64.ofNat hi) (stamp s)
    else .err 6014 (stamp s) := by
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have ok : Owner.check ((0:Ptr) == 0) (stamp s) = .ok () (stamp s) := rfl
  have load (a i : Ptr) : loadU64 a i (stamp s) = .ok ((stamp s).readU64 (a+i)) (stamp s) := rfl
  have seq : (stamp s).readU64 (b+114) = word book 114 := OwnerRead.wordAt h.im 114 (by rw [h.sz];decide)
  have price : (stamp s).readU64 (p+32) = value x 32 := FirmRun.read h.data 32 (by omega)
  have endSlot : (stamp s).readU64 (p+40) = value x 40 := FirmRun.read h.data 40 (by omega)
  have endTime : (stamp s).readU64 (p+48) = value x 48 := FirmRun.read h.data 48 wide
  have signed : ∀ a c : Ptr, (a ^^^ 0x8000000000000000) < (c ^^^ 0x8000000000000000) ↔
      a.toBitVec.toInt < c.toBitVec.toInt := fun a c => OwnerDelegate.signedOrder c a
  rw [FirmInstall.finish,MakerClock.bind alloc,MakerClock.bind clkOk,MakerClock.bind ok,
    MakerClock.bind (load p 32),MakerClock.bind (load b 114),MakerClock.bind (load (ptr s) 0),
    MakerClock.bind (load p 40),MakerClock.bind (load (ptr s) 32),MakerClock.bind (load p 48),
    FirmLengths.testThen,UInt64.add_zero,seq,price,endSlot,endTime,h.slot,h.time]
  have count : UInt64.ofNat (56+FirmDecode.size (x.drop 56))-56 =
      UInt64.ofNat (FirmDecode.size (x.drop 56)) := by
    rw [Nat.add_comm,UInt64.ofNat_add,show UInt64.ofNat 56 = 56 by rfl,UInt64.add_sub_cancel]
  simp only [live,count,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt lower,Nat.mod_eq_of_lt upper,signed]

end Program.FirmLive
