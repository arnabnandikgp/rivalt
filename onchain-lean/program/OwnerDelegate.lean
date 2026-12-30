import OwnerProof

namespace Program.OwnerDelegate
open LeanSVM Venue

theorem flipLow (x : Nat) (h : x < 2^63) : x ^^^ 2^63 = 2^63 + x := by
  apply Nat.eq_of_testBit_eq
  intro i
  rw [Nat.testBit_xor,Nat.testBit_two_pow]
  by_cases small : i < 63
  · simp [Nat.testBit_two_pow_add_gt small,show 63 ≠ i by omega]
  by_cases same : i = 63
  · subst i
    rw [Nat.testBit_two_pow_add_eq]
    simp
  have bound : 2^64 ≤ 2^i := Nat.pow_le_pow_right (by decide) (by omega)
  rw [Nat.testBit_lt_two_pow (by omega : x < 2^i),
    Nat.testBit_lt_two_pow (by omega : 2^63+x < 2^i)]
  simp [Ne.symm same]

theorem bias (x : UInt64) :
    ((x ^^^ 0x8000000000000000).toNat : Int) = x.toBitVec.toInt + 2^63 := by
  rw [UInt64.toNat_xor,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,
    show (0x8000000000000000 : UInt64).toNat = 2^63 by rfl]
  have := x.toNat_lt
  by_cases small : x.toNat < 2^63
  · rw [flipLow _ small]
    split <;> omega
  have flipped := flipLow (x.toNat - 2^63) (by omega)
  rw [Nat.add_sub_of_le (by omega : 2^63 ≤ x.toNat)] at flipped
  have back := congrArg (fun a : Nat => a ^^^ 2^63) flipped
  simp only [Nat.xor_assoc,Nat.xor_self,Nat.xor_zero] at back
  rw [← back]
  split <;> omega

theorem signedOrder (expiry now : UInt64) :
    (expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000) ↔
    now.toBitVec.toInt < expiry.toBitVec.toInt := by
  change (now ^^^ 0x8000000000000000) < (expiry ^^^ 0x8000000000000000) ↔ _
  rw [UInt64.lt_iff_toNat_lt]
  have := bias now
  have := bias expiry
  omega

theorem signedRead {xs : Wire.Bytes} {i : Nat} {u : UInt64} (h : u.toNat = Wire.read xs i 8) :
    u.toBitVec.toInt = RiskWire.signed xs i 8 := by
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,h,RiskWire.signed]
  rfl

theorem readBound (xs : Wire.Bytes) (i n : Nat) : Wire.read xs i n < 256^n := by
  unfold Wire.read
  generalize xs.drop i = ys
  induction n generalizing ys with
  | zero => simp [Wire.decode]
  | succ n ih =>
    cases ys with
    | nil => simp [Wire.decode,Nat.pow_pos]
    | cons a ys =>
      have := a.toNat_lt
      have := ih ys
      rw [List.take_succ_cons,Wire.decode,Nat.pow_succ]
      omega

def isEmpty (s : SvmState) (ix : Ptr) : Bool :=
  s.readU64 (ix+8) == 0 && s.readU64 (ix+16) == 0 &&
  s.readU64 (ix+24) == 0 && s.readU64 (ix+32) == 0

def address (xs : Wire.Bytes) := BitVec.ofNat 256 (Wire.read xs 8 32)

structure Image (s : SvmState) (ix : Ptr) (xs : Wire.Bytes) : Prop where
  length : xs.length = 49
  flags : s.readU8 (ix+48) = UInt8.ofNat (Wire.read xs 48 1)
  wordAt : ∀ i : UInt64, i.toNat ≤ 40 → (s.readU64 (ix+i)).toNat = Wire.read xs i.toNat 8

theorem empty_iff {s : SvmState} {ix : Ptr} {xs : Wire.Bytes} (h : Image s ix xs) :
    isEmpty s ix = true ↔ address xs = 0 := by
  have bound : Wire.read xs 8 32 < 2^256 := readBound xs 8 32
  have single (i : UInt64) (hi : i.toNat ≤ 40) :
      s.readU64 (ix+i) = 0 ↔ Wire.read xs i.toNat 8 = 0 := by
    rw [← UInt64.toNat_inj,h.wordAt i hi,UInt64.toNat_zero]
  rw [address, ← BitVec.toNat_inj,BitVec.toNat_ofNat,Nat.mod_eq_of_lt bound,show (0 : BitVec 256).toNat = 0 by rfl]
  simp only [isEmpty,Bool.and_eq_true,beq_iff_eq,single 8 (by decide),single 16 (by decide),
    single 24 (by decide),single 32 (by decide)]
  rw [OwnerFrame.zeroRange xs 8 8 24,OwnerFrame.zeroRange xs _ 8 16,
    OwnerFrame.zeroRange xs _ 8 8]
  simp only [and_assoc]
  rfl

def save (m ix : Ptr) : SolanaM Unit := do
  Owner.bump m 101
  memcpy (m+109) (ix+8) 41

def authorize (m ix : Ptr) (b : Bool) : SolanaM Unit := do
  SolanaM.require b 6001
  save m ix

theorem saveStep (s : SvmState) (m ix : Ptr) (valid : Bool) :
    authorize m ix valid s =
      if valid then
        match Transfer.next (s.readU64 (m+101)) with
        | some w => memcpy (m+109) (ix+8) 41 (s.writeU64 (m+101) w)
        | none => .err 6010 s
      else .err 6001 s := by
  cases valid
  · rfl
  · simp only [authorize,save,Bind.bind,SolanaM.bind,SolanaM.require,ite_true,
      SolanaM.pure,OwnerProof.bumpStep]
    cases Transfer.next (s.readU64 (m+101)) <;> rfl

theorem revokeStep (s : SvmState) (m ix : Ptr) (flag : s.readU8 (ix+48) = 0) :
    Owner.delegate m ix s = authorize m ix (isEmpty s ix && s.readU64 (ix+40) == 0) s := by
  simp only [Owner.delegate,Bind.bind,SolanaM.bind,loadU8,loadU64,rawLoadU8,rawLoadU64,
    flag,beq_self_eq_true,ite_true]
  rfl

def grant (s c : SvmState) (m ix buf : Ptr) :=
  let flags := s.readU8 (ix+48)
  let expiry := s.readU64 (ix+40)
  let limit : UInt8 := if c.readU8 (m+79) == 1 then 15 else 7
  !isEmpty s ix && flags ≤ limit &&
    (expiry ^^^ 0x8000000000000000) > (c.readU64 (buf+32) ^^^ 0x8000000000000000)

theorem grantStep (s t c : SvmState) (m ix buf : Ptr) (flag : s.readU8 (ix+48) ≠ 0)
    (alloc : stackAlloc 40 s = .ok buf t) (clock : getClock buf t = .ok 0 c) :
    Owner.delegate m ix s = authorize m ix (grant s c m ix buf) c := by
  simp only [Owner.delegate,Bind.bind,SolanaM.bind,loadU8,loadU64,rawLoadU8,rawLoadU64,
    show (s.readU8 (ix+48) == 0) = false by simp [flag],Bool.false_eq_true,ite_false,alloc,clock,
    show Owner.check (0 == (0 : UInt64)) c = .ok () c by rfl]
  rfl

def approved (a : CashWire.Raw) (xs : Wire.Bytes) (now : Int) :=
  Venue.Owner.permits (CashWire.byte a 79 == 1) (address xs)
    (RiskWire.signed xs 40 8) now (UInt8.ofNat (Wire.read xs 48 1))

theorem revokeValid {s : SvmState} {ix : Ptr} {xs : Wire.Bytes}
    (h : Image s ix xs) (flag : s.readU8 (ix+48) = 0) (a : CashWire.Raw) (now : Int) :
    (isEmpty s ix && s.readU64 (ix+40) == 0) = approved a xs now := by
  have zero : s.readU64 (ix+40) = 0 ↔ RiskWire.signed xs 40 8 = 0 := by
    have expiry : (s.readU64 (ix+40)).toBitVec.toInt = RiskWire.signed xs 40 8 := signedRead (h.wordAt 40 (by decide))
    rw [← expiry,BitVec.toInt_eq_toNat_cond,
      UInt64.toNat_toBitVec,← UInt64.toNat_inj,UInt64.toNat_zero]
    have := (s.readU64 (ix+40)).toNat_lt
    split <;> omega
  apply Bool.eq_iff_iff.mpr
  simp [approved,← h.flags,flag,Venue.Owner.permissions,empty_iff h,zero]

theorem grantValid {s c : SvmState} {ix m buf : Ptr} {xs : Wire.Bytes}
    (h : Image s ix xs) (flag : s.readU8 (ix+48) ≠ 0) (a : CashWire.Raw)
    (kind : c.readU8 (m+79) = CashWire.byte a 79) :
    grant s c m ix buf = approved a xs (c.readU64 (buf+32)).toBitVec.toInt := by
  have pos : 0 < s.readU8 (ix+48) := by
    rw [UInt8.lt_iff_toNat_lt,UInt8.toNat_zero]
    rw [Ne,← UInt8.toNat_inj,UInt8.toNat_zero] at flag
    omega
  have occupied : (!isEmpty s ix) = true ↔ address xs ≠ 0 := by
    rw [Ne,← empty_iff h]
    simp
  apply Bool.eq_iff_iff.mpr
  simp only [grant,Bool.and_eq_true,occupied,decide_eq_true_eq,signedOrder,kind,
    signedRead (h.wordAt 40 (by decide)),approved,← h.flags,Venue.Owner.permissions,flag,pos]
  rw [show (40 : UInt64).toNat = 40 by rfl]
  grind

theorem revoke {s : SvmState} {ix : Ptr} {xs : Wire.Bytes}
    (h : Image s ix xs) (flag : s.readU8 (ix+48) = 0) (m : Ptr) (a : CashWire.Raw) (now : Int) :
    Owner.delegate m ix s = authorize m ix (approved a xs now) s := by
  rw [revokeStep s m ix flag,revokeValid h flag a now]

theorem issue {s t c : SvmState} {ix m buf : Ptr} {xs : Wire.Bytes}
    (h : Image s ix xs) (flag : s.readU8 (ix+48) ≠ 0) (a : CashWire.Raw)
    (alloc : stackAlloc 40 s = .ok buf t) (clock : getClock buf t = .ok 0 c)
    (kind : c.readU8 (m+79) = CashWire.byte a 79) :
    Owner.delegate m ix s =
      authorize m ix (approved a xs (c.readU64 (buf+32)).toBitVec.toInt) c := by
  rw [grantStep s t c m ix buf flag alloc clock,grantValid h flag a kind]

end Program.OwnerDelegate
