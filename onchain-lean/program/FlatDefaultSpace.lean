import FlatDefaultInput
import LeanSVM.Verify.CpiInvokeAuto

namespace Program.FlatDefaultSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open LeanSVM.Verify.CpiInvokeAuto
open FlatDefaultInput (slot)
open BankTable (descriptor member)

def ptr (q : Slots) : Nat → Ptr
  | 0 => q.d
  | 1 => q.m
  | 2 => q.st
  | 3 => q.risk
  | 4 => q.ma
  | 5 => q.ip
  | 6 => q.layout
  | 7 => q.r
  | 8 => q.i
  | 9 => q.mint
  | 10 => q.a
  | 11 => q.v
  | 12 => q.l
  | 13 => q.x
  | 14 => q.w
  | 15 => q.pool
  | 16 => q.j
  | 17 => q.e
  | _ => q.tok

def row (b : Bundle) : Nat → Row
  | 0 => b.d
  | 1 => b.m
  | 2 => b.st
  | 3 => b.risk
  | 4 => b.ma
  | 5 => b.ip
  | 6 => b.layout
  | 7 => b.r
  | 8 => b.i
  | 9 => b.mint
  | 10 => b.a
  | 11 => b.v
  | 12 => b.l
  | 13 => b.x
  | 14 => b.w
  | 15 => b.pool
  | 16 => b.j
  | 17 => b.e
  | _ => b.tok

structure Space (q : Slots) (b : Bundle) : Prop where
  prior : ∀ i, i < 19 → (keyPtr (ptr q i)).toNat+32 ≤ (dataPtr (ptr q i)).toNat
  order : ∀ i j, i < j → j < 19 →
    (dataPtr (ptr q i)).toNat+(row b i).raw.data.length ≤ (keyPtr (ptr q j)).toNat
  window : ∀ i, i < 19 → AccWindow (ptr q i)

variable {i j : Nat}

theorem same (lt : i < 19) :
    ptr (slots p len xs) i = accPtr p xs i ∧ b.list[i]? = some (row b i) := by
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 ∨ i = 15 ∨ i = 16 ∨ i = 17 ∨ i = 18 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl <;> exact ⟨rfl,rfl⟩

theorem checked (h : StartInput.Input s p len xs rt b.list) (diff : distinct b = true) :
    Space (slots p len xs) b := by
  have count := FlatDefaultInput.count h
  have o := (FlatDefaultInput.separate h).mp diff
  constructor
  · intro i lt
    rw [(same (b:=b) lt).1]
    exact (BankSpan.before (BankSpan.bounds h.bank.wire
      (BankTable.member (i:=i) (by omega)) (o i lt))).1
  · intro i j lt bound
    obtain ⟨firstPtr,eq⟩ := same (b:=b) (p:=p) (len:=len) (xs:=xs) (i:=i) (by omega)
    have first := (BankSpan.bounds h.bank.wire (BankTable.member (i:=i) (by omega))
      (o i (by omega))).limit
    have last := BankFundSpace.slot h.bank (i:=j) (by omega) (o j bound)
    have prev := BankFundSpace.monotone h.bank (i:=i+1) (j:=j) lt (by omega)
    rw [firstPtr,(same (b:=b) bound).1,(slot h (i:=i) (by omega) (o i (by omega)) eq).2,last.key]
    omega
  · intro i lt
    rw [(same (b:=b) lt).1]
    obtain ⟨_,lo,_,_,hi⟩ := BankLayout.slot h.bank.wire
      (BankTable.member (i:=i) (by omega)) (o i lt)
    exact AccWindow.of_inAccMem88 ⟨Nat.le_trans (show STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat by decide) lo,
      by omega⟩

theorem Space.separate (sp : Space q b) (i j : Nat) (lt : i < j) (hi : j < 19) :
    (dataPtr (ptr q i)).toNat+(row b i).raw.data.length ≤ (dataPtr (ptr q j)).toNat := by
  have := sp.order i j lt hi
  have := sp.prior j hi
  omega

def apart (p : Ptr) (n : Nat) (x : Ptr) (m : Nat) :=
  p.toNat+n ≤ x.toNat ∨ x.toNat+m ≤ p.toNat

theorem Space.apart (sp : Space q b) (i j : Nat) (lt : i < 19) (hi : j < 19) (ne : i ≠ j) :
    FlatDefaultSpace.apart (dataPtr (ptr q i)) (row b i).raw.data.length
      (dataPtr (ptr q j)) (row b j).raw.data.length := by
  rcases Nat.lt_or_gt_of_ne ne with a|a
  · exact .inl (sp.separate i j a hi)
  · exact .inr (sp.separate j i a lt)

theorem Space.keys (sp : Space q b) (i j : Nat) (lt : i < 19) (hi : j < 19) :
    FlatDefaultSpace.apart (dataPtr (ptr q i)) (row b i).raw.data.length (keyPtr (ptr q j)) 32 := by
  by_cases before : i < j
  · exact .inl (sp.order i j before hi)
  right
  have f := sp.prior j hi
  by_cases eq : i = j
  · rw [eq];exact f
  · have := sp.separate j i (by omega) lt
    omega

end Program.FlatDefaultSpace
