import LaneCashCapacity

namespace Program.LaneCashSpare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashHealth (normal stress unpaid funded Policy)
open LaneCashDebt (charge used)
open LaneCashMove (Funds post)
open Portfolio (Row due)
open WideMemory (value Fits Apart Stored)
variable {s t u : SvmState} {ctx ip n : Ptr} {x : Row} {p : Policy} {m : Funds}

def build (ctx w q : Ptr) : SolanaM Unit := do
  Wide.product q w 1000000000000
  Wide.set (q+16) (← loadU64 ctx 464) 0
  Wide.add q q (q+16)

structure Frame (s t : SvmState) : Prop where
  keep : ∀ j : Ptr, j.toNat < t.stackSp.toNat ∨ s.stackSp.toNat ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp.toNat+32 = s.stackSp.toNat
  quiet : traceOf t = traceOf s

theorem noWrap (w f : Ptr) :
    (w.toNat*(1000000000000:Ptr).toNat + WideValue.join f 0) % 2^128 =
      w.toNat*unit + f.toNat := by
  have eqW : (1000000000000 : Ptr).toNat = unit := rfl
  have eqL : WideValue.join f 0 = f.toNat := by simp [WideValue.join]
  rw [eqW,eqL,Nat.mod_eq_of_lt]
  have := w.toNat_lt
  have := f.toNat_lt
  unfold unit
  omega

theorem apart32 {q j : Ptr} (a : (q+16).toNat = q.toNat+16)
    (out : j.toNat < q.toNat ∨ q.toNat+32 ≤ j.toNat) :
    WideMemory.Outside q j ∧ WideMemory.Outside (q+16) j := by
  unfold WideMemory.Outside inSpanNat
  omega

theorem write (s : SvmState) (ctx w q : Ptr)
    (below : q.toNat+32 ≤ ctx.toNat) (room : ctx.toNat+472 ≤ 2^64) :
    ∃ t, build ctx w q s = .ok () t ∧
      value t q = w.toNat * unit + (s.readU64 (ctx+464)).toNat ∧
      (∀ j : Ptr, j.toNat < q.toNat ∨ q.toNat+32 ≤ j.toNat → t.mem j = s.mem j) ∧
      t.stackSp = s.stackSp ∧ traceOf t = traceOf s := by
  have a : (q+16).toNat = q.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have b : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  have fq : Fits q := by unfold Fits;omega
  have fr : Fits (q+16) := by unfold Fits;omega
  obtain ⟨u,mul,pr⟩ := WideOperation.product s fq w 1000000000000
  have eq : u.readU64 (ctx+464) = s.readU64 (ctx+464) :=
    MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ _ => pr.keep j (by unfold WideMemory.Outside inSpanNat;omega))
  obtain ⟨v,set,tail⟩ := WideOperation.set u fr (s.readU64 (ctx+464)) 0
  obtain ⟨t,add,total⟩ := WideOperation.add v fq q (q+16)
  have apart : Apart (q+16) q := Or.inr (Nat.le_of_eq a.symm)
  have sum := total.eq
  rw [tail.other fq apart,pr.eq,tail.eq] at sum
  rw [noWrap] at sum
  refine ⟨t,?_,sum,?_,total.level.trans (tail.level.trans pr.level),
    total.quiet.trans (tail.quiet.trans pr.quiet)⟩
  · have read : loadU64 ctx 464 u = .ok (s.readU64 (ctx+464)) u := by
      rw [← eq];rfl
    rw [build,CollectSequence.bind mul,CollectSequence.bind read,CollectSequence.bind set,add]
  · intro j out
    obtain ⟨x,y⟩ := apart32 a out
    exact (total.keep j x).trans ((tail.keep j y).trans (pr.keep j x))

end Program.LaneCashSpare
