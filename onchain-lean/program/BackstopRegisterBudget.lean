import BackstopRegisterAuthority
import LaneStartCapacity
import FundChunk

namespace Program.BackstopRegisterBudget
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open LaneEndSigns LaneEndDebit LaneStartWire LaneStartRule
variable {s t : SvmState} {p lots : Ptr} {b m : Raw} {q : Terms}

def room (b : Raw) (lots : Ptr) :=
  0 < lots.toNat ∧ lots.toNat ≤ 100000000 ∧ read b.data 60 8 + lots.toNat ≤ read b.data 42 8 ∧
    read b.data 68 8 + 1 < 2^64

def record (b : Raw) (lots : Ptr) :=
  put (put b.data 68 (encode 8 (read b.data 68 8+1))) 60 (encode 8 (read b.data 60 8+lots.toNat))

def change (s : SvmState) (p : Ptr) (b : Raw) (lots : Ptr) :=
  (s.writeU64 (p+68) (word b 68+1)).writeU64 (p+60) (word b 60+lots)

variable (bi : BytesAt s p b.data) (bs : 76 ≤ b.data.length)
include bi bs

theorem step :
    LaneStart.assign p lots s =
      if 0 < lots.toNat ∧ lots.toNat ≤ 100000000 then
        if read b.data 60 8 + lots.toNat ≤ read b.data 42 8 then
          if read b.data 68 8 + 1 < 2^64 then .ok () (change s p b lots)
          else .err 6010 s
        else .err 6011 s
      else .err 6009 s := by
  have d : s.readU64 (p+60) = word b 60 := OwnerRead.wordAt bi 60 (by omega)
  have q : s.readU64 (p+68) = word b 68 := OwnerRead.wordAt bi 68 (by omega)
  have c : s.readU64 (p+42) = word b 42 := OwnerRead.wordAt bi 42 (by omega)
  have arg : (lots > 0 && lots ≤ 100000000) = true ↔
      0 < lots.toNat ∧ lots.toNat ≤ 100000000 := by
    simp [UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le]
  simp only [LaneStart.assign,Bind.bind,SolanaM.bind,SolanaM.require,arg]
  by_cases valid : 0 < lots.toNat ∧ lots.toNat ≤ 100000000
  · simp only [valid,true_and,ite_true,SolanaM.pure,loadU64,rawLoadU64,c,d,LaneStartChecked.fits,wordNat]
    by_cases enough : read b.data 60 8 + lots.toNat ≤ read b.data 42 8
    · simp only [enough,ite_true,Owner.bump,SolanaM.pure,Bind.bind,SolanaM.bind,
        loadU64,rawLoadU64,SolanaM.require,q,more,wordNat]
      by_cases next : read b.data 68 8+1 < 2^64 <;>
        simp only [next,ite_true,ite_false,SolanaM.pure,SolanaM.fail] <;> rfl
    · simp only [enough,ite_false,SolanaM.fail]
  · simp only [valid,ite_false,SolanaM.fail]

theorem updated (ok : room b lots) :
    FundChunk.Chunk s (change s p b lots) p b.data.length (record b lots) := by
  obtain ⟨_,_,bound,fit⟩ := ok
  have one := StoreImage.word bi 68 (word b 68+1) (by omega)
  have size := length64 b.data 68 (word b 68+1) (by omega)
  have two := StoreImage.word one.data 60 (word b 60+lots) (by omega)
  have len := length64 (write64 b.data 68 (word b 68+1)) 60 (word b 60+lots) (by omega)
  have out := StoreImage.compose one two len.symm
  have high := (word b 42).toNat_lt
  rw [wordNat] at high
  have used : (word b 60+lots).toNat = read b.data 60 8 + lots.toNat := by
    rw [UInt64.toNat_add,wordNat,Nat.mod_eq_of_lt (by omega)]
  have advance : (word b 68+1).toNat = read b.data 68 8+1 := by
    rw [UInt64.toNat_add,wordNat,show (1:UInt64).toNat = 1 by rfl,Nat.mod_eq_of_lt fit]
  rw [write64,write64,used,advance] at out len
  rw [write64,advance] at size
  exact ⟨len.trans size,out,rfl⟩


theorem admission : LaneStart.assign p lots s = .ok () t ↔ room b lots ∧ t=change s p b lots := by
  rw [step bi bs]
  unfold room
  repeat' split
  all_goals simp [eq_comm] <;> omega

end Program.BackstopRegisterBudget
