import TickMemberWeight

namespace Program.TickMemberFrame
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents TickMemberFunds TickMemberWeight

/-! Scratch can grow below the incoming stack pointer. All other
writes are confined to the 83-byte member buffer. -/
structure Frame (s t : SvmState) (dst : Ptr) (n : Nat) : Prop where
  level : t.stackSp.toNat+n = s.stackSp.toNat
  quiet : traceOf t = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    j.toNat < dst.toNat ∨ dst.toNat+83 ≤ j.toNat → t.mem j = s.mem j

structure Separate (s : SvmState) (p r : Ptr) : Prop where
  basis : s.stackSp.toNat ≤ (p+65).toNat
  checkpoint : s.stackSp.toNat ≤ r.toNat
  trade : s.stackSp.toNat ≤ (r+16).toNat
  funding : s.stackSp.toNat ≤ (r+32).toNat

variable {s t u : SvmState} {dst p r a : Ptr} {n k : Nat} {l : Rivalt.Risk.Leg}

theorem compose (one : Frame s t dst n) (two : Frame t u dst k) : Frame s u dst (n+k) := by
  have h := one.level
  have g := two.level
  exact ⟨by omega,two.quiet.trans one.quiet,
    fun i hi out => (two.keep i (by omega) out).trans (one.keep i hi out)⟩

theorem wide {value : Nat} (e : Stored s t a value) (lo : dst.toNat ≤ a.toNat)
    (hi : a.toNat+16 ≤ dst.toNat+83) : Frame s t dst 0 :=
  ⟨by rw [e.level,Nat.add_zero],e.quiet,
    fun i _ out => e.keep i (by unfold Outside inSpanNat;omega)⟩

theorem source {v : Int} (f : Frame s t dst n) (h : Source s dst a v)
    (hi : s.stackSp.toNat ≤ a.toNat) : Source t dst a v := by
  refine ⟨h.fits,h.outside,Eq.trans (unchanged h.fits ?_) h.read⟩
  intro i lo lt
  have := h.outside
  exact f.keep i (by omega) (by omega)

theorem words (f : Frame s t dst n) (sep : Separate s p r) (h : Words s dst p r l) :
    Words t dst p r l :=
  ⟨source f h.basis sep.basis,source f h.checkpoint sep.checkpoint,
    source f h.trading sep.trade,source f h.funding sep.funding⟩

theorem advance (f : Frame s t dst n) (sep : Separate s p r) : Separate t p r := by
  obtain ⟨_,_,_,_⟩ := sep
  have := f.level
  exact ⟨by omega,by omega,by omega,by omega⟩

theorem low (s : SvmState) (a : Ptr) :
    (s.readU64 a).toNat = value s a % 2^64 := by
  have cap := (s.readU64 a).toNat_lt
  unfold value WideValue.join;omega

theorem upper (a : Ptr) (room : a.toNat+83 ≤ 2^64) (n : Nat) (h : n ≤ 75) :
    (a+UInt64.ofNat n).toNat = a.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)

end Program.TickMemberFrame
