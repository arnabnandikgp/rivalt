import LaneEndTail

namespace Program.LaneEndPrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}

theorem restore (xs : Bytes) (i k : Nat) (fit : i+k ≤ xs.length) :
    put xs i (encode k (read xs i k)) = xs := by
  rw [put,width,← LaneEndEventWord.slice _ _ _ fit,← List.drop_drop,List.append_assoc,
    List.take_append_drop,List.take_append_drop]

theorem wide (size : row.data.length = 100) :
    read row.data 76 16 = read row.data 76 8 + 2^64 * read row.data 84 8 := by
  simp only [Wire.read]
  rw [show 16 = 8+8 by rfl,List.take_add,ObservePrice.append,List.drop_drop,
    show ((row.data.drop 76).take 8).length = 8 by simp;omega]

theorem valid (im : At s r 100 row) :
    ((s.readU64 (r+84) == 0 && s.readU64 (r+76) < 1000000000000) = true ↔
      read row.data 76 16 < unit) ∧
    (read row.data 76 16 < unit → (s.readU64 (r+76)).toNat = read row.data 76 16) := by
  have size := im.size
  rw [Bool.and_eq_true,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,decide_eq_true_eq,
    UInt64.lt_iff_toNat_lt,show (84:Ptr) = UInt64.ofNat 84 by rfl,
    show (76:Ptr) = UInt64.ofNat 76 by rfl,read64 im.image 84 (by omega),read64 im.image 76 (by omega),
    wide size,unit,show (1000000000000:Ptr).toNat = 1000000000000 by rfl]
  omega

def output (row : Raw) (value : Nat) :=
  set (set row 76 16 value) 92 8 (read row.data 92 8+1)

theorem sameHigh (size : row.data.length = 100) (ok : read row.data 76 16 < unit)
    (value : Nat) (bound : value < 2^64) :
    put row.data 76 (encode 8 value) = put row.data 76 (encode 16 value) := by
  rw [wide size,unit] at ok
  have zero : read row.data 84 8 = 0 := by omega
  have keep := restore row.data 84 8 (by omega)
  rw [zero] at keep
  have join := GovernEdit.adjacent row.data (encode 8 value) (encode 8 0) 76 (by rw [width,width];omega)
  rw [width,LaneEndStore.swap _ _ _ 76 84 (by rw [width];decide) (by rw [width];omega) |>.symm,
    keep] at join
  rw [LaneEndEventWord.low _ bound]
  exact join

theorem fields (size : row.data.length = 100) (checked : fits row 92) (v : Ptr) :
    (output row v.toNat).data.length = 100 ∧
    read (output row v.toNat).data 76 8 = v.toNat ∧
    read (output row v.toNat).data 92 8 = read row.data 92 8+1 := by
  have a : 76+16 ≤ row.data.length := by omega
  have b : 92+8 ≤ (set row 76 16 v.toNat).data.length := by rw [len a];omega
  have whole : read (output row v.toNat).data 76 16 = v.toNat := by
    rw [output,same b (.inl (by decide)),store a (by have := v.toNat_lt;omega)]
  have new : (output row v.toNat).data.length = 100 := by rw [output,len b,len a,size]
  rw [wide new] at whole
  refine ⟨new,?_,?_⟩
  · have := v.toNat_lt
    omega
  · rw [output,store b checked]

theorem write (im : At s r 100 row) (ok : read row.data 76 16 < unit)
    (counter : StoreImage.Updated s t r (next row 92).data) (v : Ptr) :
    StoreImage.Updated s (t.writeU64 (r+76) v) r (output row v.toNat).data := by
  have old := im.size
  have sz := LaneEndCounter.size im (i:=92) (by decide)
  have result := StoreImage.word counter.data 76 v (by omega)
  have change := StoreImage.compose counter result (length64 _ 76 v (by omega)).symm
  simp only [write64,next,LaneEndWire.set] at change
  rw [LaneEndStore.swap _ _ _ _ _ (by rw [width];decide) (by rw [width];omega),sameHigh old ok _ v.toNat_lt] at change
  exact change

end Program.LaneEndPrior
