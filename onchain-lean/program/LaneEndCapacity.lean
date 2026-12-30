import LaneEndSteps

namespace Program.LaneEndCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

open LaneEndSigns LaneEndDebit

def room (b lane : Raw) :=
  (byte lane 190).toNat = 1 →
    read lane.data 142 8 ≤ read b.data 60 8 ∧ read b.data 68 8 + 1 < 2^64

def used (b lane : Raw) := read b.data 60 8 -
  if (byte lane 190).toNat = 1 then read lane.data 142 8 else 0

def seq (b lane : Raw) := read b.data 68 8 + if (byte lane 190).toNat = 1 then 1 else 0

def record (b lane : Raw) := set (set b 60 8 (used b lane)) 68 8 (seq b lane)

def change (s : SvmState) (p : Ptr) (b lane : Raw) :=
  (s.writeU64 (p+68) (word b 68+1)).writeU64 (p+60) (word b 60-word lane 142)

variable {b lane : Raw} {p : Ptr}
    (bi : BytesAt s p b.data) (bs : b.data.length = 76)
    (li : BytesAt s l lane.data) (ls : lane.data.length = 191)
include bi bs li ls

theorem step :
    LaneEndSteps.budget p l s =
      if (byte lane 190).toNat = 1 then
        if read lane.data 142 8 ≤ read b.data 60 8 then
          if read b.data 68 8 + 1 < 2^64 then .ok () (change s p b lane)
          else .err 6010 s
        else .err 6010 s
      else .ok () s := by
  have a : s.readU8 (l+190) = byte lane 190 := AccountImage.asByte li 190 (by omega)
  have live : (s.readU8 (l+190) == 1) = true ↔ (byte lane 190).toNat = 1 := by
    rw [a,beq_iff_eq,← UInt8.toNat_inj];rfl
  have c : s.readU64 (l+142) = word lane 142 := OwnerRead.wordAt li 142 (by omega)
  have d : s.readU64 (p+60) = word b 60 := OwnerRead.wordAt bi 60 (by omega)
  have q : s.readU64 (p+68) = word b 68 := OwnerRead.wordAt bi 68 (by omega)
  simp only [LaneEndSteps.budget,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,live]
  by_cases yes : (byte lane 190).toNat = 1
  · simp only [yes,ite_true,SolanaM.bind,loadU64,rawLoadU64,c,d,SolanaM.require,
      decide_eq_true_eq,UInt64.le_iff_toNat_le,wordNat]
    by_cases enough : read lane.data 142 8 ≤ read b.data 60 8
    · simp only [enough,ite_true,Owner.bump,SolanaM.pure,Bind.bind,SolanaM.bind,
        loadU64,rawLoadU64,SolanaM.require,q,more,wordNat]
      by_cases next : read b.data 68 8+1 < 2^64 <;>
        simp only [next,ite_true,ite_false,SolanaM.pure,SolanaM.fail] <;> rfl
    · simp only [enough,ite_false,SolanaM.fail]
  · simp only [yes,ite_false];rfl

omit li ls in
theorem returned (yes : (byte lane 190).toNat = 1) (ok : room b lane) :
    StoreImage.Updated s (change s p b lane) p (record b lane).data := by
  obtain ⟨bound,fit⟩ := ok yes
  have one := StoreImage.word bi 68 (word b 68+1) (by omega)
  have size := length64 b.data 68 (word b 68+1) (by omega)
  have two := StoreImage.word one.data 60 (word b 60-word lane 142) (by omega)
  have len := length64 (write64 b.data 68 (word b 68+1)) 60 (word b 60-word lane 142) (by omega)
  have out := StoreImage.compose one two len.symm
  have diff : (word b 60-word lane 142).toNat = used b lane := by
    rw [UInt64.toNat_sub_of_le,wordNat,wordNat,used,ite_eq_left yes]
    rw [UInt64.le_iff_toNat_le,wordNat,wordNat];exact bound
  have advance : (word b 68+1).toNat = seq b lane := by
    rw [UInt64.toNat_add,wordNat,show (1:UInt64).toNat = 1 by rfl,
      Nat.mod_eq_of_lt fit,seq,ite_eq_left yes]
  rw [LaneEndStore.words _ _ _ 60 68 (by decide) (by omega),write64,write64,diff,advance] at out
  exact out

omit li ls in
theorem unchanged (no : (byte lane 190).toNat ≠ 1) :
    (record b lane).data = b.data := by
  have a : s.readU64 (p+60) = word b 60 := OwnerRead.wordAt bi 60 (by omega)
  have q : s.readU64 (p+68) = word b 68 := OwnerRead.wordAt bi 68 (by omega)
  have x := CashLedger.same bi 60 (by omega) a
  have y := CashLedger.same bi 68 (by omega) q
  rw [write64,wordNat] at x y
  simp only [record,LaneEndWire.set,used,seq,no,ite_false,Nat.sub_zero,Nat.add_zero,x,y]

theorem receipt :
    (room b lane ∧ ∃ post, LaneEndSteps.budget p l s = .ok () post ∧
      StoreImage.Updated s post p (record b lane).data) ∨
    (¬room b lane ∧ LaneEndSteps.budget p l s = .err 6010 s) := by
  rw [step bi bs li ls]
  by_cases yes : (byte lane 190).toNat = 1
  · rw [ite_eq_left yes]
    by_cases ok : room b lane
    · obtain ⟨a,q⟩ := ok yes
      rw [ite_eq_left a,ite_eq_left q]
      exact .inl ⟨ok,_,rfl,returned bi bs yes ok⟩
    · right
      refine ⟨ok,?_⟩
      split
      · rename_i a
        rw [ite_eq_right (fun q => ok (fun _ => ⟨a,q⟩))]
      · rfl
  · rw [ite_eq_right yes,unchanged bi bs yes]
    exact .inl ⟨fun eq => (yes eq).elim,s,rfl,bi,fun _ _ => rfl,rfl⟩

omit bi bs li ls in
theorem host (ma pos : Raw) (prior counter : Nat) (led : Ledger)
    (k : Bool) (money : LaneEndMoney.Money) (b lane : Raw) :
    writeBudget b (LaneEndRule.changed (initial b ma lane pos prior counter led) k money) =
      record b lane := rfl

end Program.LaneEndCapacity
