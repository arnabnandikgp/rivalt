import WideOctet

namespace Program.WideScan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory WideOperation WideStep

/-! Read each multiplier byte from memory and process it from high
to low. The read bank may overlap other inputs, never the outputs. -/

def scan (q r a b d : Ptr) : Nat → SolanaM Unit
  | 0 => pure ()
  | i+1 => do
    Wide.octet q r a d (← loadU8 b (UInt64.ofNat i)).toUInt64
    scan q r a b d i

structure Layout (q r a b d : Ptr) : Prop extends WideStep.Layout q r a d where
  fb : Fits b
  qb : Apart q b
  rb : Apart r b

variable {s t : SvmState} {q r a b d : Ptr}

theorem byte (s : SvmState) (fit : Fits b) (i : Nat) (small : i < 16) :
    (s.readU8 (b+UInt64.ofNat i)).toUInt64.toNat = value s b / 256^i % 256 := by
  have im := bytes s b fit
  have hi : i < (encode 16 (value s b)).length := by rw [width];exact small
  rw [UInt8.toNat_toUInt64,SvmState.readU8,im.data i hi,OwnerImage.encodedByte,UInt8.toNat_ofNat',
    Nat.shiftRight_eq_div_pow,Nat.pow_mul]

theorem run (h : Layout q r a b d) (i : Nat) (small : i ≤ 16)
    (pre : Prefix s q r a d (value s b / 256^i)) :
    ∃ t, scan q r a b d i s = .ok () t ∧ Frame s t q r ∧ Prefix t q r a d (value s b) := by
  induction i generalizing s with
  | zero =>
    rw [Nat.pow_zero,Nat.div_one] at pre
    exact ⟨s,rfl,⟨fun _ _ _ => rfl,rfl,rfl⟩,pre⟩
  | succ i ih =>
    let v := (s.readU8 (b+UInt64.ofNat i)).toUInt64
    have len : v.toNat < 256 := by rw [show v.toNat = _ from byte s h.fb i (by omega)];omega
    have op := WideOctet.octet h.toLayout v len (value s b / 256^(i+1))
    have index : 256*(value s b / 256^(i+1))+v.toNat = value s b / 256^i := by
      rw [show v.toNat = _ from byte s h.fb i (by omega),Nat.pow_succ,← Nat.div_div_eq_div_mul,
        Nat.div_add_mod]
    rw [index] at op
    obtain ⟨u,first,frame,next⟩ := op s pre (Nat.lt_of_le_of_lt (Nat.div_le_self ..) (size s b))
    have same := frame.other h.fb h.qb h.rb
    obtain ⟨post,last,f,done⟩ := ih (s := u) (by omega) (by rw [same];exact next)
    rw [same] at done
    refine ⟨post,?_,frame.thenFrame f,done⟩
    rw [scan]
    exact (bind_ok_iff ..).mpr ⟨_,s,rfl,(bind_ok_iff ..).mpr ⟨_,_,first,last⟩⟩

theorem result (h : Layout q r a b d) (i : Nat) (small : i ≤ 16)
    (fit : value s b < 256^i) (pre : Prefix s q r a d 0) :
    ∃ t, scan q r a b d i s = .ok () t ∧ Frame s t q r ∧
      value t q = value s b*value s a/value s d ∧ value t r = value s b*value s a%value s d := by
  obtain ⟨t,op,f,eq,lt,_⟩ := run (s := s) h i small
    (by rw [Nat.div_eq_of_lt fit];exact pre)
  rw [f.other h.fa h.qa h.ra,f.other h.fd h.qd h.rd] at eq
  rw [f.other h.fd h.qd h.rd] at lt
  refine ⟨t,op,f,?_⟩
  have pos : 0 < value s d := by omega
  rw [← eq,Nat.add_comm,Nat.add_mul_div_right _ _ pos,Nat.div_eq_of_lt lt,Nat.zero_add,
    Nat.add_mul_mod_self_right,Nat.mod_eq_of_lt lt]
  exact ⟨rfl,rfl⟩

theorem nine (h : Layout q r a b d)
    (fit : value s b < 2^72) (pre : Prefix s q r a d 0) :
    ∃ t, scan q r a b d 9 s = .ok () t ∧ Frame s t q r ∧
      value t q = value s b*value s a/value s d ∧ value t r = value s b*value s a%value s d :=
  result h 9 (by decide) fit pre

end Program.WideScan
