import FirmRule

namespace Program.FirmWrite
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}

def state (s : SvmState) (b : Ptr) (e : Env) (book : Raw) (msg : Bytes) (move : Bool) :=
  let n := word book 114+1
  if move then
    (((s.writeU64 (b+114) n).writeU64 (b+130) (value msg 16)).writeU64 (b+154) e.slot).writeU64
      (b+162) e.time
  else
    ((s.writeU64 (b+106) (word book 106+1)).writeU64 (b+114) n).writeU8 (b+186) 0

def Done (s t : SvmState) (b : Ptr) (xs : Bytes) :=
  StoreImage.Updated s t b xs ∧ xs.length = 1750

theorem start (im : BytesAt s b book.data) (size : book.data.length = 1750) :
    Done s s b book.data := ⟨⟨im,fun _ _ => rfl,rfl⟩,size⟩

theorem save {xs : Bytes} (h : Done s t b xs) (i : Nat) (n : UInt64) (fit : i+8 ≤ 1750) :
    Done s (t.writeU64 (b+UInt64.ofNat i) n) b (write64 xs i n) := by
  have room : i+8 ≤ xs.length := by rw [h.2];exact fit
  have len := length64 xs i n room
  exact ⟨StoreImage.compose h.1 (StoreImage.word h.1.data i n room) len.symm,len.trans h.2⟩

theorem written (im : BytesAt s b book.data) (size : book.data.length = 1750)
    (e : Env) (msg : Bytes) (move : Bool) :
    Done s (state s b e book msg move) b (changed e book msg move).data := by
  have h := start im size
  cases move
  · have one := save h 106 (word book 106+1) (by decide)
    have two := save one 114 (word book 114+1) (by decide)
    have last := StoreImage.byte two.1.data 186 0 (by rw [two.2];decide)
    have len := (overwrite _ [0] 186 (show 186+[(0:UInt8)].length ≤
      (write64 (write64 book.data 106 (word book 106+1)) 114 (word book 114+1)).length by
        rw [two.2];decide)).1
    exact ⟨StoreImage.compose two.1 last len.symm,len.trans two.2⟩
  · have one := save h 114 (word book 114+1) (by decide)
    have two := save one 130 (value msg 16) (by decide)
    have three := save two 154 e.slot (by decide)
    exact save three 162 e.time (by decide)

end Program.FirmWrite
