import ReceiptMaterialInput
import LeanSVM.Verify.CpiInvokeAuto

namespace Program.ReceiptMaterialSpace
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open LeanSVM.Verify.CpiInvokeAuto
open ReceiptMaterialInput (slot)
open BankTable (descriptor member)

def ptr (q : Slots) : Nat → Ptr
  | 0 => q.d
  | 1 => q.m
  | 2 => q.ma
  | 3 => q.ip
  | 4 => q.ex
  | 5 => q.l
  | 6 => q.r
  | 7 => q.g
  | _ => q.res

def row (b : Bundle) : Nat → Row
  | 0 => b.d
  | 1 => b.m
  | 2 => b.ma
  | 3 => b.ip
  | 4 => b.ex
  | 5 => b.l
  | 6 => b.r
  | 7 => b.g
  | _ => b.res

structure Space (q : Slots) (b : Bundle) : Prop where
  prior : ∀ i, i < b.size → (keyPtr (ptr q i)).toNat+32 ≤ (dataPtr (ptr q i)).toNat
  order : ∀ i j, i < j → j < b.size →
    (dataPtr (ptr q i)).toNat+(row b i).raw.data.length ≤ (keyPtr (ptr q j)).toNat
  window : ∀ i, i < b.size → AccWindow (ptr q i)

variable {i j : Nat}

theorem same (lt : i < b.size) :
    ptr (slots p len xs) i = accPtr p xs i ∧ b.list[i]? = some (row b i) := by
  have := ReceiptMaterialInput.bounds b
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 by omega)
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  all_goals first | exact ⟨rfl,rfl⟩ | skip
  have ex : b.extra = true := by cases h : b.extra <;> simp [Bundle.size,h] at *
  exact ⟨rfl,by simp [Bundle.list,ex,row]⟩

theorem checked (h : StartInput.Input s p len xs rt b.list) (diff : distinct b = true) :
    Space (slots p len xs) b := by
  have count := ReceiptMaterialInput.count h
  have o := (ReceiptMaterialInput.separate h).mp diff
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

theorem Space.separate (sp : Space q b) (i j : Nat) (lt : i < j) (hi : j < b.size) :
    (dataPtr (ptr q i)).toNat+(row b i).raw.data.length ≤ (dataPtr (ptr q j)).toNat := by
  have := sp.order i j lt hi
  have := sp.prior j hi
  omega

def apart (p : Ptr) (n : Nat) (x : Ptr) (m : Nat) :=
  p.toNat+n ≤ x.toNat ∨ x.toNat+m ≤ p.toNat

theorem Space.apart (sp : Space q b) (i j : Nat) (lt : i < b.size) (hi : j < b.size) (ne : i ≠ j) :
    ReceiptMaterialSpace.apart (dataPtr (ptr q i)) (row b i).raw.data.length
      (dataPtr (ptr q j)) (row b j).raw.data.length := by
  rcases Nat.lt_or_gt_of_ne ne with a|a
  · exact .inl (sp.separate i j a hi)
  · exact .inr (sp.separate j i a lt)

theorem Space.keys (sp : Space q b) (i j : Nat) (lt : i < b.size) (hi : j < b.size) :
    ReceiptMaterialSpace.apart (dataPtr (ptr q i)) (row b i).raw.data.length (keyPtr (ptr q j)) 32 := by
  by_cases before : i < j
  · exact .inl (sp.order i j before hi)
  right
  have f := sp.prior j hi
  by_cases eq : i = j
  · rw [eq];exact f
  · have := sp.separate j i (by omega) lt
    omega

end Program.ReceiptMaterialSpace
