import LaneControlDepth

namespace Program.LaneControlBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerManageRule (changed valid)
open MakerManageFields (Image fields prefixField generation checked oldPrice)
open MakerInitRule (part)
open LaneControlWire (payload)
variable {msg : Bytes} {reg lane book : Raw} {e : MakerRule.Env}

def linked (reg lane book : Raw) :=
  book.account.key = key lane 78 ∧ book.account.program = key reg 110 ∧
  book.executable = false ∧ book.account.writable = true ∧ book.data.length = 619 ∧
  book.data.take 8 = MakerRule.bookTag ∧ byte book 8 = 1 ∧
  key book 10 = key reg 46 ∧ key book 106 = key lane 46 ∧
  read book.data 138 4 = read reg.data 10 4 ∧ key book 42 = key reg 14

def verified (reg lane book : Raw) (msg : Bytes) :=
  linked reg lane book ∧ part book.data 190 429 = part msg 24 429 ∧
    read msg 8 8 + 1 < 2^64 ∧ read book.data 182 8 = read msg 8 8 + 1 ∧
    part book.data 142 40 = part msg 453 40

variable (wide : 493 ≤ msg.length)
    (size : 619 ≤ book.data.length)
    (ok : valid e book (payload msg) = true)
include wide size

theorem unchanged : linked reg lane (changed book (payload msg)) ↔ linked reg lane book := by
  have h := fields (book:=book) (msg:=payload msg) size (Nat.le_of_eq (LaneControlWire.map wide).length.symm)
  have same (i n : Nat) (fits : i+n ≤ 142) :
      read (changed book (payload msg)).data i n = read book.data i n :=
    congrArg decode (prefixField h i n fits)
  have tag : (changed book (payload msg)).data.take 8 = book.data.take 8 :=
    prefixField h 0 8 (by decide)
  simp only [linked,h.size,tag,byte,key,same 8 1 (by decide),same 10 32 (by decide),
    same 106 32 (by decide),same 138 4 (by decide),same 42 32 (by decide)]
  rfl

include ok

omit size in
theorem epoch : read book.data 182 8 = read msg 8 8 ∧ read msg 8 8+1 < 2^64 := by
  have bound : read msg 8 8 < 2^64 := OwnerDelegate.readBound _ _ _
  have eq := congrArg UInt64.toNat (MakerManageRule.admitted ok).1
  have top := (MakerManageRule.admitted ok).2.2.2
  have limit : read book.data 182 8 < 2^64 := OwnerDelegate.readBound _ _ _
  simp only [word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound,Nat.mod_eq_of_lt limit,
    LaneControlWire.epoch (LaneControlWire.map wide)] at eq top
  exact ⟨eq,eq ▸ top⟩

theorem readback : verified reg lane (changed book (payload msg)) msg ↔ linked reg lane book := by
  have wire := LaneControlWire.map wide
  have h := fields (book:=book) (msg:=payload msg) size (Nat.le_of_eq wire.length.symm)
  rw [verified,unchanged wide size,h.shape,wire.curve,h.terms,wire.delegation,
    generation h ok,(epoch wide ok).1]
  simp only [and_true,(epoch wide ok).2]

theorem quality (price : Raw) (old : read price.data 42 8 = read book.data 182 8)
    (runtime : MakerRule.Env) (request : Bytes) :
    MakerShape.Valid (changed book (payload msg)).data 190 ∧
    MakerQuoteRule.live runtime request (changed book (payload msg)) price = false := by
  have h := fields (book:=book) (msg:=payload msg) size (Nat.le_of_eq (LaneControlWire.map wide).length.symm)
  exact ⟨checked h size ok,oldPrice h ok price old runtime request⟩

end Program.LaneControlBook
