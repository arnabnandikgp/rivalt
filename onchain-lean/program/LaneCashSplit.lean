import LaneCashGap

namespace Program.LaneCashSplit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashDebt (used charge dust)
open CollectCharge (billed)
open WideMemory (value Fits Apart Stored)
open LaneCashGap (gap)
variable {s t u : SvmState} {ctx fraction : Ptr} {d : Nat}

def billedAt (ctx : Ptr) : SolanaM Ptr := do
  let n ← Collect.ceiling (ctx+208) 1000000000000
  Wide.product (ctx+224) n 1000000000000
  Wide.sub (ctx+224) (ctx+224) (ctx+208)
  return n

def take (ctx n fraction : Ptr) : SolanaM Unit := do
  let dust := ctx+224
  let g ← loadU64 dust 0
  if g == 0 then
    storeU64 ctx 144 n
    storeU64 ctx 464 fraction
  else
    let tail := 1000000000000 - g
    if fraction >= tail then
      storeU64 ctx 144 (n-1)
      storeU64 ctx 464 (fraction-tail)
      Wide.set dust 0 0
    else
      storeU64 ctx 144 n
      storeU64 ctx 464 0
      storeU64 dust 0 (g+fraction)

theorem factor (ctx fraction : Ptr) (s : SvmState) :
    LaneCashRisk.splitDebt ctx fraction s =
    (do let n ← billedAt ctx; take ctx n fraction : SolanaM Unit) s := by
  simp only [LaneCashRisk.splitDebt,billedAt,take,Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure]
  split <;> (try split) <;> (try split) <;> rfl

theorem high (read : value s (ctx+208) = d) (lt : ¬ billed d < 2^64) :
    LaneCashRisk.splitDebt ctx fraction s = .err 6012 s := by
  have err : Collect.ceiling (ctx+208) 1000000000000 s = .err 6012 s := by
    rw [CollectCeiling.read _ _ _ (by decide) (by decide),read,CollectCeiling.answer]
    exact ite_eq_right lt
  simp only [LaneCashRisk.splitDebt,Bind.bind,SolanaM.bind,err]

theorem result (room : ctx.toNat+472 ≤ 2^64) (read : value s (ctx+208) = d)
    (bound : billed d < 2^64) :
    ∃ t, billedAt ctx s = .ok (UInt64.ofNat (billed d)) t ∧
      Stored s t (ctx+224) (gap d) ∧ (t.readU64 (ctx+224)).toNat = gap d ∧
      t.readU64 (ctx+224+8) = 0 := by
  have x : (ctx+208).toNat = ctx.toNat+208 := u64_add_ofNat_toNat_noWrap (k := 208) (by omega)
  have y : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k := 224) (by omega)
  have fit : Fits (ctx+224) := by unfold Fits;omega
  let n := UInt64.ofNat (billed d)
  have bill : n.toNat = billed d := Nat.mod_eq_of_lt bound
  have pay : Collect.ceiling (ctx+208) 1000000000000 s = .ok n s := by
    rw [CollectCeiling.read _ _ _ (by decide) (by decide),read,CollectCeiling.answer]
    exact ite_eq_left bound
  obtain ⟨u,mul,v⟩ := WideOperation.product s fit n 1000000000000
  obtain ⟨t,sub,w⟩ := WideOperation.sub u fit (ctx+224) (ctx+208)
  have gh := (LaneCashGap.exactGap d).1
  have g := (LaneCashGap.exactGap d).2.1
  unfold unit at gh g
  have eq : (2^128 + billed d * 1000000000000 - d) % 2^128 = gap d := by omega
  rw [v.eq,v.other (show Fits (ctx+208) by unfold Fits;omega)
    (by unfold Apart;omega),read,bill,show (1000000000000:Ptr).toNat = 1000000000000 by rfl,eq] at w
  refine ⟨t,?_,Stored.append v w,?_⟩
  · simp only [billedAt,Bind.bind,SolanaM.bind,pay,mul,sub,Pure.pure,SolanaM.pure];rfl
  · have words := w.eq
    unfold value WideValue.join at words
    have low := (t.readU64 (ctx+224)).toNat_lt
    exact ⟨by omega,UInt64.toNat_inj.mp (by change _ = 0;omega)⟩

end Program.LaneCashSplit
