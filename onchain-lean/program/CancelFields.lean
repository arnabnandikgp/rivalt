import CancelReceipt

namespace Program.CancelFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

open FundChunk (Chunk)
open CancelFunds (close)
variable {n : Nat} {xs ys : Bytes}

open CancelStores (image state)
open CancelSave (pad save signal)
variable {packed : Bool}

open CancelPadding (padded)

open CancelImage (saved result)
open PlaceReceipt (Result)

variable {i k : Nat}

theorem keep (a b : Bytes) (eq : a.take k = b.take k) (lo : i+n ≤ k) :
    Wire.read a i n = Wire.read b i n := by
  have part (xs : Bytes) : Wire.read xs i n = Wire.read (xs.take k) i n := by
    simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ k-i)]
  rw [part,eq,← part]

theorem beforePut (xs ys : Bytes) (i k : Nat) (fit : i+ys.length ≤ xs.length) (early : k ≤ i) :
    (Wire.put xs i ys).take k = xs.take k := by
  have eq := congrArg (List.take k) (overwrite xs ys i fit).2.1
  simpa only [List.take_take,Nat.min_eq_left early] using eq

theorem last (len : xs.length = 390) (bound : k ≤ 390) (packed : Bool) :
    (padded xs k packed).length = 390 ∧ (padded xs k packed).take k = xs.take k := by
  cases packed
  · exact ⟨len,rfl⟩
  have left : (xs.take k).length = k := by rw [List.length_take,len,Nat.min_eq_left bound]
  simp only [padded,ite_true,List.length_append,left,List.length_replicate]
  refine ⟨by omega,?_⟩
  exact List.take_left' left

structure Fields (xs ys : Bytes) (j : Nat) (revision : Ptr) (expired : Bool) : Prop where
  length : ys.length = 390
  before : ys.take (j+8) = xs.take (j+8)
  revisionAt : Wire.read ys (j+8) 8 = (revision+1).toNat
  placed : Wire.read ys (j+16) 8 = Wire.read xs (j+16) 8
  basis : Wire.read ys (j+24) 8 = Wire.read xs (j+24) 8
  remaining : Wire.read ys (j+32) 8 = 0
  risk : Wire.read ys (j+40) 8 = 0
  fee : Wire.read ys (j+48) 8 = 0
  status : Wire.read ys (j+56) 1 = if expired then 4 else 3

theorem closed (len : xs.length = 390) (bound : j+57 ≤ 390) (revision : Ptr) (expired packed : Bool) :
    Fields xs (result xs j revision expired packed) j revision expired := by
  let a := write64 xs (j+8) (revision+1)
  let b := write64 a (j+32) 0
  let c := write64 b (j+40) 0
  let d := write64 c (j+48) 0
  let state : UInt8 := if expired then 4 else 3
  let y := Wire.put d (j+56) [state]
  have al : a.length = 390 := (length64 _ _ _ (by omega)).trans len
  have bl : b.length = 390 := (length64 _ _ _ (by omega)).trans al
  have cl : c.length = 390 := (length64 _ _ _ (by omega)).trans bl
  have dl : d.length = 390 := (length64 _ _ _ (by omega)).trans cl
  have st : j+56+[state].length ≤ d.length := by rw [List.length_singleton];omega
  have dist := overwrite d [state] (j+56) st
  obtain ⟨size,unchanged⟩ := last (dist.1.trans dl) bound packed
  change Fields xs (padded y (j+57) packed) j revision expired
  have eq (i n : Nat) (fit : i+n ≤ j+56) :
      Wire.read (padded y (j+57) packed) i n = Wire.read d i n :=
    (keep _ _ unchanged (by omega)).trans (disjointPut _ _ _ _ _ st (.inl fit))
  refine ⟨size,?_,?_,?_,?_,?_,?_,?_,?_⟩
  · have pre := congrArg (List.take (j+8)) unchanged
    rw [List.take_take,List.take_take,Nat.min_eq_left (by omega)] at pre
    rw [pre,beforePut _ _ _ _ st (by omega)]
    simp only [d,c,b,a,write64]
    rw [beforePut _ _ _ _ (by rw [width];change j+48+8 ≤ c.length;omega) (by omega),
      beforePut _ _ _ _ (by rw [width];change j+40+8 ≤ b.length;omega) (by omega),
      beforePut _ _ _ _ (by rw [width];change j+32+8 ≤ a.length;omega) (by omega),
      beforePut _ _ _ _ (by rw [width];omega) (by omega)]
  · rw [eq _ _ (by omega),disjoint64 c _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 b _ _ (by omega) _ _ (.inl (by omega)),disjoint64 a _ _ (by omega) _ _ (.inl (by omega)),
      read_write64 _ _ _ (by omega)]
  · rw [eq _ _ (by omega),disjoint64 c _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 b _ _ (by omega) _ _ (.inl (by omega)),disjoint64 a _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 _ _ _ (by omega) _ _ (.inr (by omega))]
  · rw [eq _ _ (by omega),disjoint64 c _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 b _ _ (by omega) _ _ (.inl (by omega)),disjoint64 a _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 _ _ _ (by omega) _ _ (.inr (by omega))]
  · rw [eq _ _ (by omega),disjoint64 c _ _ (by omega) _ _ (.inl (by omega)),
      disjoint64 b _ _ (by omega) _ _ (.inl (by omega)),read_write64 _ _ _ (by omega)]
    rfl
  · rw [eq _ _ (by omega),disjoint64 c _ _ (by omega) _ _ (.inl (by omega)),
      read_write64 _ _ _ (by omega)]
    rfl
  · rw [eq _ _ (by omega),read_write64 _ _ _ (by omega)]
    rfl
  · rw [keep _ _ unchanged (by omega),Wire.read]
    have status := dist.2.2.1
    rw [List.length_singleton] at status
    rw [status]
    cases expired <;> rfl

end Program.CancelFields
