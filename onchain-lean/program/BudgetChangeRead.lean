import BudgetChangeSigned

namespace Program.BudgetChangeRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime distinct)
open AccountView (dataPtr)
open Governance (field)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BankTable (descriptor record)
open BudgetChangeBank (Written)
open StartInput (Input)
variable {i : Nat} {r : Row}

-- As in the initial projection, immutable account flags and keys come
-- from the runtime descriptor. Read lamports and data from final memory.
def row (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) : Row :=
  ⟨record t p xs i,t.readU64 (accPtr p xs i+ABI.accLamportsOffset)⟩

def output (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row t p xs 0,row t p xs 1,row t p xs 2,row t p xs 3]

variable (h : Input s p len xs rt [g,c,m,b])
    (diff : distinct g c m b)
    (wr : Written s t (dataPtr (accPtr p xs 3)) b.raw.data msg)
include h diff wr

omit wr in
private theorem orig (idx : i < 4) : (descriptor xs i).isDup = false := by
  obtain ⟨a,d,e,f⟩ := (StartInput.separate h).mpr diff
  rcases show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 by omega with rfl|rfl|rfl|rfl <;> assumption

private theorem extract (idx : i < 4) (atIndex : [g,c,m,b][i]? = some r)
    (same : data.length = r.raw.data.length)
    (im : BytesAt t (dataPtr (accPtr p xs i)) data) :
    row t p xs i = {r with raw := {r.raw with data := data}} := by
  have n := StartInput.many h
  have within : i < xs.length := by omega
  have original := orig h diff idx
  have field := BankFundSpace.slot h.bank within original
  have bound := BankFundSpace.monotone h.bank (i:=i) (j:=3) (by omega) (by omega)
  have target := (BankFundSpace.slot h.bank (i:=3) (by omega) (orig h diff (by decide))).data
  have endBound := (dataPtr (accPtr p xs 3)).toNat_lt
  have lo := h.bank.low
  have base := field.low
  have pos := field.funds
  have hold : t.readU64 (accPtr p xs i+ABI.accLamportsOffset) =
      s.readU64 (accPtr p xs i+ABI.accLamportsOffset) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => wr.frame j (by omega) (.inl (by omega)))
  have slot := StartInput.slot h within original atIndex
  have bal := hold.trans slot.1.balance
  have bytes := BankWire.readback t _ _ im
  rw [same,slot.2] at bytes
  have eq := Option.some.inj (atIndex.symm.trans (h.original i within original))
  rw [row,bal,eq]
  unfold record BankWire.raw
  rw [bytes]

private theorem earlier (idx : i < 3) (atIndex : [g,c,m,b][i]? = some r) :
    row t p xs i = r := by
  have n := StartInput.many h
  have within : i < xs.length := by omega
  have original := orig h diff (i:=i) (by omega)
  have limit := (BankSpan.bounds h.bank.wire (BankTable.member within) original).limit
  have bound := BankFundSpace.monotone h.bank (i:=i+1) (j:=3) (by omega) (by omega)
  have target := (BankFundSpace.slot h.bank (i:=3) (by omega) (orig h diff (by decide))).data
  have slot := StartInput.slot h within original atIndex
  have hi := Nat.le_trans h.bank.low slot.1.high
  rw [←slot.2] at limit
  have im : BytesAt t (dataPtr (accPtr p xs i)) r.raw.data := by
    refine ⟨slot.1.data.fits,?_⟩
    intro j lt
    have fit := slot.1.data.fits
    have pos : (dataPtr (accPtr p xs i)+UInt64.ofNat j).toNat =
      (dataPtr (accPtr p xs i)).toNat + j := u64_add_ofNat_toNat_noWrap (by omega)
    exact (wr.frame _ (by omega) (.inl (by omega))).trans (slot.1.data.data j lt)
  exact extract h diff wr (by omega) atIndex rfl im

theorem readback : output t p xs = result g c m b msg := by
  rw [output,earlier h diff wr (i:=0) (r:=g) (by decide) rfl,
    earlier h diff wr (i:=1) (r:=c) (by decide) rfl,
    earlier h diff wr (i:=2) (r:=m) (by decide) rfl,
    extract h diff wr (i:=3) (r:=b) (by decide) rfl wr.fields.size wr.image]
  rfl

end Program.BudgetChangeRead
