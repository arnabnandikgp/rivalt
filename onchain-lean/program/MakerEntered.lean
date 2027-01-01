import MakerOriginal

namespace Program.MakerEntered
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  Ready e (row s p xs 0) (row s p xs 1) (row s p xs 2) len (UInt64.ofNat xs.length)

abbrev Fields (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  MakerClock.Input t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.message p xs) e (row s p xs 0) (row s p xs 1) (row s p xs 2) (message s p xs len)

include h

theorem spec (three : xs.length = 3) (uniq : BankOriginal.Unique xs) :
    Spec s (gate p len xs s) 192 (Prepared s p xs len e) :=
  MakerAccess.authorized (access h three uniq) len _

omit h in
theorem order (tab : BankTable.Table s p xs len) (three : xs.length = 3) :
    (name (accPtr p xs 1)).toNat+32 ≤ (data (accPtr p xs 2)).toNat := by
  have x := BankTable.bound (i := 1) tab (by omega)
  have y := BankTable.bound (i := 2) tab (by omega)
  have low := (BankSpan.before x).1
  have high := (BankSpan.disjoint x y).2
  exact Nat.le_trans low (Nat.le_trans (Nat.le_add_right _ _) high)

theorem inputs (three : xs.length = 3) (uniq : BankOriginal.Unique xs)
    (fr : Frame s t 192) (good : Prepared s p xs len e) : Fields s t p xs len e := by
  obtain ⟨nb,na⟩ := MakerGuard.size good
  have act := (MakerWire.image h (by omega) (uniq 0 (by omega))).info.address
  have who := keyAfter act fr
  have book := MakerHeader.later (MakerWire.image h (by omega) (uniq 1 (by omega))) fr
  have price := MakerHeader.later (MakerWire.image h (by omega) (uniq 2 (by omega))) fr
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have level := fr.level
  have room := h.room
  have align := h.align
  have below := h.input.low
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  exact ⟨good.1,who,book.info.address,order ⟨h.input.wire,h.input.low,uniq⟩ three,book.bytes,
    book.above,price.bytes,OwnerScratch.keepInput im hi (GovernInput.below fr),by omega,nb,na,
    by rw [message,BankWire.length];exact good.2.2.2.2.1,
    trace.2.1.trans h.slot,by rw [trace.1,h.time],by omega,by omega,by omega⟩

theorem entered (ok : gate p len xs s = .ok () t) :
    xs.length = 3 ∧ BankOriginal.Unique xs ∧ Prepared s p xs len e ∧
      Frame s t 192 ∧ Fields s t p xs len e := by
  obtain ⟨three,orig⟩ := MakerOriginal.original h ok
  have check := spec h three orig
  have read := check.iff.mp ⟨t,ok⟩
  have frame := check.frame t ok
  exact ⟨three,orig,read,frame,inputs h three orig frame read⟩

end Program.MakerEntered
