import ProducerMembers

namespace Program.ProducerFormat
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRule
variable {s : SvmState} {p d : Ptr} {a b : Raw}

abbrev size (a : Raw) := UInt64.ofNat a.data.length

theorem length (im : View s p a) :
    AccountView.dataLen p s = .ok (size a) s := by
  have len := OwnerAdmission.readLength im.info (size a)
    (by rw [size,UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.fit])
  exact congrArg (fun v => SvmStep.ok v s) len

theorem tag (im : View s p a) (h : 4 ≤ a.data.length) (k : UInt32) :
    (s.readU32 (AccountView.dataPtr p) == k) = (Wire.read a.data 0 4 == k.toNat) := by
  have seen := read32 im.bytes 0 h
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at seen
  rw [Bool.eq_iff_iff,beq_iff_eq,beq_iff_eq,← UInt32.toNat_inj,seen]

theorem registered (x : View s p a) (y : View s d b) (h : a.data.length = 36) :
    pubkeyEq (AccountView.dataPtr p + 4) (AccountView.keyPtr d) s =
      .ok (key a 4 == b.account.key) s := by
  refine (pubkeyEq_ok_iff ..).mpr ⟨?_,rfl⟩
  rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq]
  exact (AccountImage.keyEq (AccountImage.asKey x.bytes 4 (by omega)) y.info.address.bytes.data).symm

theorem bounds (im : View s d b) :
    (45 < size b && size b ≤ 1048576) = (45 < b.data.length && b.data.length ≤ 1048576) := by
  apply Bool.eq_iff_iff.mpr
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    size,UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.fit]
  rfl

theorem step (x : View s p a) (y : View s d b) :
    ProducerCode.format p d s = if linked a b then .ok (size b) s else .err 6014 s := by
  have len : (size a == 36) = (a.data.length == 36) := by
    rw [Bool.eq_iff_iff,beq_iff_eq,beq_iff_eq,← UInt64.toNat_inj,size,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt x.fit]
    rfl
  rw [ProducerCode.format,MakerClock.bind (length x),len]
  by_cases ha : a.data.length = 36
  · have start : SolanaM.require (a.data.length == 36) 6014 s = .ok () s := by rw [ha];rfl
    rw [MakerClock.bind start]
    have word : loadU32 (AccountView.dataPtr p) 0 s =
        .ok (s.readU32 (AccountView.dataPtr p)) s := by simp [loadU32,rawLoadU32]
    rw [MakerClock.bind word,tag x (by omega),requireKeyEq,GovernRole.assoc]
    by_cases ok : Wire.read a.data 0 4 = 2
    · have pass : SolanaM.require (Wire.read a.data 0 4 == (2:UInt32).toNat) 6014 s =
          .ok () s := by rw [ok];rfl
      rw [MakerClock.bind pass,MakerClock.bind (registered x y ha)]
      by_cases keyOk : key a 4 = b.account.key
      · have right : SolanaM.require (key a 4 == b.account.key) 6014 s = .ok () s := by
          rw [keyOk,beq_self_eq_true];rfl
        rw [MakerClock.bind right,MakerClock.bind (length y),bounds y]
        by_cases range : 45 < b.data.length ∧ b.data.length ≤ 1048576
        · have endTag := tag y (by omega) 3
          simp only [linked,ha,ok,keyOk,range.1,range.2,beq_self_eq_true,decide_true,Bool.true_and,
            Bind.bind,SolanaM.bind,SolanaM.require,ite_true,loadU32,rawLoadU32,UInt64.add_zero,
            SolanaM.pure,endTag,Pure.pure]
          rw [show (3:UInt32).toNat = 3 by rfl]
          cases (Wire.read b.data 0 4 == 3) <;> rfl
        · have no : (45 < b.data.length && b.data.length ≤ 1048576) = false := by
            apply Bool.eq_false_iff.mpr
            intro okRange
            apply range
            simpa using okRange
          rw [no,ite_eq_right (by simp [linked,range,and_assoc])]
          rfl
      · rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp keyOk),ite_eq_right (by simp [linked,keyOk])]
        rfl
    · have no : (Wire.read a.data 0 4 == (2:UInt32).toNat) = false :=
        Bool.eq_false_iff.mpr (mt beq_iff_eq.mp ok)
      rw [no,ite_eq_right (by simp [linked,ok])]
      rfl
  · rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp ha),ite_eq_right (by simp [linked,ha])]
    rfl

end Program.ProducerFormat
