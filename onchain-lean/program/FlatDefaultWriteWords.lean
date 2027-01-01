import FlatDefaultChain

namespace Program.FlatDefaultWriteWords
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
open StoreImage (Updated)
open WideMemory (Fits Stored value)
open WideValue (join)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load)
open CollectSequence (bind)
variable {a d more : Bytes} {off i n0 size0 : Nat} {x y : Ptr}

open FlatDefaultChain (Chain init)

theorem doubleAt (h : Chain s t p a d off) (i : Nat) (x y : Ptr) (n : Nat)
    (eq : join x y = n) (room : i+16 ≤ a.length) (prior : off ≤ i := by decide) :
    ∃ u, (do
      storeU64 p (UInt64.ofNat i) x
      storeU64 p (UInt64.ofNat (i+8)) y : SolanaM Unit) t = .ok () u ∧
      Chain s u p a (put d i (encode 16 n)) (i+16) := by
  obtain ⟨u,run,out⟩ := h.double i x y n eq room prior
  refine ⟨u,?_,out⟩
  simp only [Wide.set,storeU64,UInt64.add_zero,UInt64.add_assoc,UInt64.ofNat_add] at run ⊢
  exact run

theorem together (xs ys zs : Bytes) (i : Nat) (room : i+ys.length ≤ xs.length) :
    put (put xs i ys) (i+ys.length) zs = put xs i (ys ++ zs) := by
  let pre := xs.take i ++ ys
  have size : pre.length = i+ys.length := by
    simp only [pre,List.length_append,List.length_take,Nat.min_eq_left (by omega : i ≤ xs.length)]
  have eq : put xs i ys = pre ++ xs.drop (i+ys.length) := rfl
  rw [eq,put,← size,List.take_left,← List.drop_drop,List.drop_left,List.drop_drop,size]
  simp only [put,pre,List.length_append,List.append_assoc,Nat.add_assoc]

def clear (p : Ptr) : SolanaM Unit := do
  storeU64 p 97 0
  storeU64 p 105 0
  storeU64 p 113 0
  storeU64 p 121 0

theorem cleared (im : BytesAt s p a) (wide : 157 ≤ a.length) :
    ∃ u, clear p s = .ok () u ∧ Chain s u p a (put a 97 (encode 32 0)) 129 := by
  obtain ⟨v,first,f⟩ := doubleAt (init im) 97 0 0 0 rfl (by omega)
  obtain ⟨u,second,g⟩ := doubleAt f 113 0 0 0 rfl (by omega)
  have zero : put (put a 97 (encode 16 0)) 113 (encode 16 0) = put a 97 (encode 32 0) := by
    have eq := together a (encode 16 0) (encode 16 0) 97 (by rw [width];omega)
    rw [width] at eq
    exact eq
  rw [zero] at g
  refine ⟨u,?_,g⟩
  have assoc : clear p = (do
      (do storeU64 p (UInt64.ofNat 97) 0;storeU64 p (UInt64.ofNat (97+8)) 0)
      storeU64 p (UInt64.ofNat 113) 0
      storeU64 p (UInt64.ofNat (113+8)) 0 : SolanaM Unit) := by
    rw [GovernRole.assoc];rfl
  rw [assoc,bind first]
  exact second

end Program.FlatDefaultWriteWords
