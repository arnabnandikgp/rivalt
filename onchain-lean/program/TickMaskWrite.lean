import TickAdjust

namespace Program.TickMaskWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell TickPatch

/-! During departure a nonempty cell keeps its bit. Arrival sets the
bit even when the cell already has members. -/
def change (old off : Ptr) (add clear : Bool) :=
  if add then old ||| (1 <<< off) else
    if clear then old &&& ((0xffffffffffffffff : Ptr) - (1 <<< off)) else old

def write (a off : Ptr) (add clear : Bool) : SolanaM Unit := do
  if add then
    storeU64 a 33 ((← loadU64 a 33) ||| (1 <<< off))
  else
    if clear then storeU64 a 33 ((← loadU64 a 33) &&& ((0xffffffffffffffff : Ptr) - (1 <<< off)))

theorem updated (s : SvmState) (a off : Ptr) (add clear : Bool) (room : a.toNat+41 ≤ 2^64) :
    ∃ t, write a off add clear s = .ok () t ∧
      t.readU64 (a+33) = change (s.readU64 (a+33)) off add clear ∧
      (∀ j, ¬ inSpanNat (a+33) 8 j → t.mem j = s.mem j) ∧
      OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧ t.stackSp = s.stackSp := by
  have pos : (a+33).toNat = a.toNat+33 := u64_add_ofNat_toNat_noWrap (k := 33) (by omega)
  have keep (v : Ptr) (j : Ptr) (no : ¬ inSpanNat (a+33) 8 j) :
      (s.writeU64 (a+33) v).mem j = s.mem j := by
    unfold inSpanNat at no
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  cases add
  · cases clear
    · exact ⟨s,rfl,rfl,fun _ _ => rfl,rfl,rfl⟩
    · exact ⟨s.writeU64 (a+33) (change (s.readU64 (a+33)) off false true),
        rfl,SvmState.readU64_writeU64_same ..,keep _,rfl,rfl⟩
  · exact ⟨s.writeU64 (a+33) (change (s.readU64 (a+33)) off true clear),
      rfl,SvmState.readU64_writeU64_same ..,keep _,rfl,rfl⟩

theorem retained (bits i : Nat) (h : bits.testBit i = true) : bits ||| 2^i = bits := by
  apply Nat.eq_of_testBit_eq
  intro j
  by_cases same : i = j
  · subst j
    simp [h]
  · simp [Nat.testBit_or,same]

theorem mask {s : SvmState} {a : Ptr} {raw : Raw} {i : Nat} (bits : (s.readU64 (a+33)).toNat =
    Wire.read raw.data 33 8) (off : i < 64)
    (d : Venue.Tick.Cell) (add clear : Bool) (set : add = true → d.count ≠ 0)
    (reset : add = false → (clear = true ↔ d.count = 0))
    (stay : add = false → clear = false → (Wire.read raw.data 33 8).testBit i = true) :
    (change (s.readU64 (a+33)) (UInt64.ofNat i) add clear).toNat = bitmap raw i d := by
  have fit : 2^i < 2^64 := Nat.pow_lt_pow_right (by decide) off
  have sh : ((1:Ptr) <<< UInt64.ofNat i).toNat = 2^i := by
    rw [UInt64.toNat_shiftLeft,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega : i < 2^64),
      Nat.mod_eq_of_lt off,
      Nat.shiftLeft_eq,UInt64.toNat_one,Nat.one_mul,Nat.mod_eq_of_lt fit]
  cases add
  · cases clear
    · have nz := mt (reset rfl).mpr (by decide)
      simp only [change,Bool.false_eq_true,ite_false,bits,bitmap,ite_eq_right (mt beq_iff_eq.mp nz),
        retained _ _ (stay rfl rfl)]
    · have z := (reset rfl).mp rfl
      have le : ((1:Ptr) <<< UInt64.ofNat i) ≤ 0xffffffffffffffff :=
        UInt64.le_iff_toNat_le.mpr (by rw [sh,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl];omega)
      simp only [change,Bool.false_eq_true,ite_false,ite_true,bitmap,z,beq_self_eq_true,
        UInt64.toNat_and,UInt64.toNat_sub_of_le _ _ le,sh,bits]
      rfl
  · simp only [change,ite_true,UInt64.toNat_or,sh,bits,bitmap,ite_eq_right (mt beq_iff_eq.mp (set rfl))]

end Program.TickMaskWrite
