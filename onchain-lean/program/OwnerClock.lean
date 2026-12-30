import OwnerEvents

/-! The successful clock syscall writes a 40-byte record below the
current stack pointer. The expiry comparison reads its final word. -/
namespace Program.OwnerClock
open LeanSVM LeanSVM.Verify OwnerScratch OwnerEvents

structure Aligned (s : SvmState) : Prop where
  space : 144 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0

def buffer (t : SvmState) := t.stackSp-40

def stamp (t : SvmState) : SvmState :=
  let p := buffer t
  let c := {t with stackSp := p}
  let c := c.writeU64 p t.slot
  let c := c.writeU64 (p+8) t.epochStartTimestamp
  let c := c.writeU64 (p+16) t.epoch
  let c := c.writeU64 (p+24) t.leaderScheduleEpoch
  c.writeU64 (p+32) t.unixTimestamp

theorem timestamp {s t : SvmState} (aligned : Aligned s)
    (level : t.stackSp.toNat + 104 = s.stackSp.toNat) :
    getClock (buffer t) {t with stackSp := buffer t} = .ok 0 (stamp t) ∧
    Below t (stamp t) (buffer t) ∧ traceOf (stamp t) = traceOf t ∧
    (stamp t).readU64 (buffer t+32) = t.unixTimestamp := by
  obtain ⟨room,under,multiple⟩ := aligned
  let p := buffer t
  have position : p.toNat + 40 = t.stackSp.toNat := by
    unfold p buffer
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _; omega),show (40:UInt64).toNat = 40 by rfl]
    omega
  have nonzero : (p == 0) = false := by
    rw [beq_eq_false_iff_ne,Ne,← UInt64.toNat_inj,UInt64.toNat_zero]
    omega
  have valid : (p.toNat ≥ ACC_MEM_LO.toNat || p.toNat % 8 != 0) = false := by
    simp [show p.toNat < ACC_MEM_LO.toNat by omega,show p.toNat % 8 = 0 by omega]
  refine ⟨?_,?_,?_,?_⟩
  · change getClock p {t with stackSp := p} = _
    simp only [getClock,sysGetClock,nonzero,valid,Bool.false_eq_true,ite_false]
    rfl
  · have start : Below t {t with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
    have a := writeWord start 0 t.slot (by change p.toNat+0+8 ≤ _; omega)
    rw [UInt64.add_zero] at a
    have b := writeWord a 8 t.epochStartTimestamp (by change p.toNat+8+8 ≤ _; omega)
    have c := writeWord b 16 t.epoch (by change p.toNat+16+8 ≤ _; omega)
    have d := writeWord c 24 t.leaderScheduleEpoch (by change p.toNat+24+8 ≤ _; omega)
    exact writeWord d 32 t.unixTimestamp (by change p.toNat+32+8 ≤ _; omega)
  · simp only [stamp,wordTrace]
    rfl
  · exact SvmState.readU64_writeU64_same _ _ _

end Program.OwnerClock
