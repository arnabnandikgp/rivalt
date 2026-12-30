import WideStep

namespace Program.WideOctet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory WideOperation WideRemainder WideStep

theorem bit (v mask : UInt64) (i : Nat) (m : mask.toNat = 2^i) :
    bval (v &&& mask) = v.toNat / 2^i % 2 := by
  have eq : v &&& mask = 0 ↔ v.toNat.testBit i = false := by
    rw [← UInt64.toNat_inj,UInt64.toNat_zero,UInt64.toNat_and,m]
    constructor
    · intro h
      have check := congrArg (fun x => Nat.testBit x i) h
      simpa [Nat.testBit_and,Nat.testBit_two_pow] using check
    · intro low
      apply Nat.eq_of_testBit_eq
      intro k
      by_cases h : i = k
      · subst k;simp [Nat.testBit_and,low]
      · simp [Nat.testBit_and,h]
  simp only [bval,eq,Nat.testBit_eq_decide_div_mod_eq]
  split <;> rename_i h <;> simp at h <;> omega

theorem byte (v : UInt64) (fit : v.toNat < 256) (n : Nat) :
    2*(2*(2*(2*(2*(2*(2*(2*n+bval (v &&& 128))+bval (v &&& 64))+bval (v &&& 32))+bval (v &&& 16))+bval (v &&& 8))+bval (v &&& 4))+bval (v &&& 2))+bval (v &&& 1) =
      256*n+v.toNat := by
  rw [bit v 128 7 rfl,
    bit v 64 6 rfl,
    bit v 32 5 rfl,
    bit v 16 4 rfl,
    bit v 8 3 rfl,
    bit v 4 2 rfl,
    bit v 2 1 rfl,
    bit v 1 0 rfl]
  omega

variable {s : SvmState} {q r a d : Ptr} {n : Nat}

def Advances (q r a d : Ptr) (op : SolanaM Unit) (n m : Nat) : Prop :=
  ∀ s, Prefix s q r a d n → m < 2^128 →
    ∃ t, op s = .ok () t ∧ Frame s t q r ∧ Prefix t q r a d m

theorem next {rest : SolanaM Unit} {m : Nat} (h : Layout q r a d) (b : Ptr)
    (step : Advances q r a d rest (2*n+bval b) m) (fit : 2*n+bval b ≤ m) :
    Advances q r a d (Wide.step q r a d b >>= fun _ => rest) n m := by
  intro s pre room
  obtain ⟨t,op,frame,out⟩ := advance h b pre (Nat.lt_of_le_of_lt fit room)
  obtain ⟨u,last,f,p⟩ := step t out room
  exact ⟨u,(bind_ok_iff ..).mpr ⟨(),_,op,last⟩,frame.thenFrame f,p⟩

theorem octet (h : Layout q r a d) (v : UInt64) (fit : v.toNat < 256) (n : Nat) :
    Advances q r a d (Wide.octet q r a d v) n (256*n+v.toNat) := by
  rw [← byte v fit n,Wide.octet]
  refine next h (v &&& 128) ?_ (by omega)
  refine next h (v &&& 64) ?_ (by omega)
  refine next h (v &&& 32) ?_ (by omega)
  refine next h (v &&& 16) ?_ (by omega)
  refine next h (v &&& 8) ?_ (by omega)
  refine next h (v &&& 4) ?_ (by omega)
  refine next h (v &&& 2) ?_ (by omega)
  exact fun _ pre room => advance h (v &&& 1) pre room

end Program.WideOctet
