import LaneCashSpare

namespace Program.LaneCashCompare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashHealth (normal stress unpaid funded Policy)
open LaneCashDebt (charge used)
open LaneCashMove (Funds post)
open Portfolio (Row due)
open WideMemory (value Fits Apart Stored)
variable {s t u : SvmState} {ctx ip n : Ptr} {x : Row} {p : Policy} {m : Funds}

open LaneCashSpare (build Frame)

def finish (ctx left w : Ptr) : SolanaM Ptr := do
  let q ← stackAlloc 32
  build ctx w q
  SolanaM.require (!(← Wide.less q (ctx+112))) 6012
  return left

theorem after (ctx left w : Ptr) :
    (do
      let q ← stackAlloc 32
      Wide.product q w 1000000000000
      Wide.set (q+16) (← loadU64 ctx 464) 0
      Wide.add q q (q+16)
      SolanaM.require (!(← Wide.less q (ctx+112))) 6012
      return left : SolanaM Ptr) = finish ctx left w := by
  simp only [finish,build,GovernRole.assoc]

theorem factor (ctx ip n : Ptr) (s : SvmState) :
    LaneCashRisk.funded ctx ip n s =
    (do let pair ← LaneCashCapacity.atoms ctx (s.readU64 (ip+45))
          (s.readU64 (ip+137)) (s.readU64 (ctx+144)) n
        finish ctx pair.1 pair.2 : SolanaM Ptr) s := by
  have get (p : Ptr) (k : Ptr) : loadU64 p k s = .ok (s.readU64 (p+k)) s := rfl
  rw [LaneCashRisk.funded,CollectSequence.bind (get ip 45),CollectSequence.bind (get ip 137),
    CollectSequence.bind (get ctx 144)]
  simp only [LaneCashCapacity.atoms,after,GovernRole.assoc,CreateInvoke.pureBind]
  <;> rfl

theorem compare (s : SvmState) (ctx left w : Ptr) (space : 32 ≤ s.stackSp.toNat)
    (below : s.stackSp.toNat ≤ ctx.toNat) (room : ctx.toNat+472 ≤ 2^64) :
    ∃ t, Frame s t ∧ finish ctx left w s =
      if value s (ctx+112) ≤ w.toNat * unit + (s.readU64 (ctx+464)).toNat
      then .ok left t else .err 6012 t := by
  let q := s.stackSp-32
  have d : q.toNat+32 = s.stackSp.toNat := by
    unfold q
    rw [UInt64.toNat_sub_of_le s.stackSp 32 (UInt64.le_iff_toNat_le.mpr space),
      show (32:Ptr).toNat = 32 by rfl]
    omega
  have alloc : stackAlloc 32 s = .ok q {s with stackSp := q} := rfl
  obtain ⟨t,h,total,keep,level,quiet⟩ :=
    LaneCashSpare.write {s with stackSp := q} ctx w q (by omega) room
  change t.stackSp = q at level
  have a : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have loss : value t (ctx+112) = value s (ctx+112) :=
    WideMemory.unchanged (by unfold Fits;omega)
      (fun j _ _ => keep j (by omega))
  refine ⟨t,⟨fun j ex => keep j (by rw [level] at ex;omega),by rw [level];exact d,quiet⟩,?_⟩
  rw [finish,CollectSequence.bind alloc,CollectSequence.bind h,
    CollectSequence.bind (WideOperation.less t q (ctx+112)),loss]
  change value t q = w.toNat * unit + (s.readU64 (ctx+464)).toNat at total
  rw [total]
  simp only [SolanaM.require,Bool.not_eq_true',decide_eq_false_iff_not,Nat.not_lt]
  split <;> rfl

end Program.LaneCashCompare
