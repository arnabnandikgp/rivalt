import BudgetChangeGate
import BudgetChangeFields
import OwnerDual

namespace Program.BudgetChangeStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeGate (save)

abbrev untouched (p x : Ptr) :=
  x.toNat < p.toNat + 42 ∨ (p.toNat + 60 ≤ x.toNat ∧ x.toNat < p.toNat + 68) ∨
    p.toNat + 76 ≤ x.toNat

structure Written (s t : SvmState) (p : Ptr) (data msg : Bytes) : Prop where
  image : BytesAt t p (updated data msg)
  frame : ∀ x, untouched p x → t.mem x = s.mem x
  quiet : traceOf t = traceOf s

def post (s : SvmState) (p : Ptr) (data msg : Bytes) : SvmState :=
  let a := s.writeU64 (p+42) (UInt64.ofNat (limit msg))
  let b := a.writeU16 (p+50) (UInt16.ofNat (stress msg))
  let c := b.writeU64 (p+52) (UInt64.ofNat (revision data)+1)
  c.writeU64 (p+68) (UInt64.ofNat (sequence data)+1)

theorem saved : save p data msg s = .ok () (post s p data msg) := rfl

private theorem succ (n : Nat) (small : n + 1 < 2^64) :
    (UInt64.ofNat n + 1).toNat = n + 1 := by
  rw [UInt64.toNat_add,UInt64.toNat_ofNat',show (1:UInt64).toNat = 1 by rfl,
    Nat.mod_eq_of_lt (by omega : n < 2^64),Nat.mod_eq_of_lt small]

theorem stored (im : BytesAt s p data) (size : 76 ≤ data.length)
    (ok : valid data msg) : Written s (post s p data msg) p data msg := by
  refine ⟨?_,?_,rfl⟩
  · have a := StoreImage.word im 42 (UInt64.ofNat (limit msg)) (by omega)
    have l1 := length64 data 42 (UInt64.ofNat (limit msg)) (by omega)
    have b := OwnerDual.half a.data 50 (UInt16.ofNat (stress msg)) (by omega)
    have l2 := (overwrite (write64 data 42 (UInt64.ofNat (limit msg)))
      (encode 2 (UInt16.ofNat (stress msg)).toNat) 50 (by rw [width];omega)).1
    have c := StoreImage.word b.data 52 (UInt64.ofNat (revision data)+1) (by omega)
    have l3 := length64 (Wire.put (write64 data 42 (UInt64.ofNat (limit msg))) 50
      (encode 2 (UInt16.ofNat (stress msg)).toNat)) 52 (UInt64.ofNat (revision data)+1) (by omega)
    have d := (StoreImage.word c.data 68 (UInt64.ofNat (sequence data)+1) (by omega)).data
    simp only [write64,succ _ ok.2.1,succ _ ok.2.2,UInt64.toNat_ofNat',UInt16.toNat_ofNat',
      Nat.mod_eq_of_lt (show limit msg < 2^64 from OwnerDelegate.readBound msg 16 8),
      Nat.mod_eq_of_lt (show stress msg < 2^16 from OwnerDelegate.readBound msg 24 2)] at d
    exact d
  · intro x no
    unfold untouched at no
    have := im.fits
    have a : (p+42).toNat = p.toNat + 42 := u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
    have b : (p+50).toNat = p.toNat + 50 := u64_add_ofNat_toNat_noWrap (k:=50) (by omega)
    have c : (p+52).toNat = p.toNat + 52 := u64_add_ofNat_toNat_noWrap (k:=52) (by omega)
    have d : (p+68).toNat = p.toNat + 68 := u64_add_ofNat_toNat_noWrap (k:=68) (by omega)
    unfold post
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

end Program.BudgetChangeStore
