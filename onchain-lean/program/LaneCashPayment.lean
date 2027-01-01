import LaneCashWordsImage

namespace Program.LaneCashPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashDebt (used charge dust)
open CollectCharge (billed)
open WideMemory (value Fits Apart Stored)
open LaneCashGap (gap)
variable {s t u : SvmState} {ctx fraction : Ptr} {d : Nat}

open LaneCashWordsImage (store image)
open LaneCashWords (Bill)

structure Result (s t : SvmState) (ctx : Ptr) (d f : Nat) : Prop where
  debit : (t.readU64 (ctx+144)).toNat = charge d f
  remainder : (t.readU64 (ctx+464)).toNat + used d f = f
  extra : value t (ctx+224) = dust d f
  resource : value t (ctx+208) = d
  keep : ∀ j : Ptr, (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < ctx.toNat+224 ∨ ctx.toNat+240 ≤ j.toNat) →
    (j.toNat < ctx.toNat+464 ∨ ctx.toNat+472 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem account {b : Bill} {f : Nat} (room : ctx.toNat+472 ≤ 2^64)
    (read : value s (ctx+208) = d) (prev : Stored s u (ctx+224) (gap d))
    (next : Stored (store u ctx b) t (ctx+224) b.extra.toNat)
    (values : b.atoms.toNat = charge d f ∧ b.left.toNat + used d f = f ∧ b.extra.toNat = dust d f) :
    Result s t ctx d f := by
  have a : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have x : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k:=224) (by omega)
  have z : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  have y : (ctx+208).toNat = ctx.toNat+208 := u64_add_ofNat_toNat_noWrap (k:=208) (by omega)
  have h := next.keep
  unfold WideMemory.Outside inSpanNat at h
  have keep (j : Ptr) (lo : j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat)
      (mid : j.toNat < ctx.toNat+224 ∨ ctx.toNat+240 ≤ j.toNat)
      (hi : j.toNat < ctx.toNat+464 ∨ ctx.toNat+472 ≤ j.toNat) : t.mem j = s.mem j := by
    rw [h j (by omega),store,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact prev.keep j (by unfold WideMemory.Outside inSpanNat;omega)
  have left : t.readU64 (ctx+144) = (u.writeU64 (ctx+144) b.atoms).readU64 (ctx+144) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    rw [h j (by omega),store,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
  have right : t.readU64 (ctx+464) = (store u ctx b).readU64 (ctx+464) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo hi => h j (by omega))
  have stable : value t (ctx+208) = value s (ctx+208) :=
    WideMemory.unchanged (by unfold Fits;omega) (fun j lo hi => keep j (by omega) (by omega) (by omega))
  rw [SvmState.readU64_writeU64_same] at left
  rw [store,SvmState.readU64_writeU64_same] at right
  refine ⟨?_,?_,next.eq.trans values.2.2,stable.trans read,keep,?_,?_⟩
  · rw [left];exact values.1
  · rw [right];exact values.2.1
  · rw [next.level];exact prev.level
  · rw [next.quiet,store,wordTrace,wordTrace];exact prev.quiet

theorem paid (room : ctx.toNat+472 ≤ 2^64) (read : value s (ctx+208) = d)
    (bound : billed d < 2^64) (fraction : Ptr) :
    ∃ t, LaneCashRisk.splitDebt ctx fraction s = .ok () t ∧ Result s t ctx d fraction.toNat := by
  obtain ⟨u,run,stored,low,high⟩ := LaneCashSplit.result room read bound
  let n := UInt64.ofNat (billed d)
  have bill : n.toNat = billed d := Nat.mod_eq_of_lt bound
  have amounts := LaneCashWords.bounded (f:=fraction) bill low
  have out := image u ctx n fraction high room
  refine ⟨_,?_,account room read stored out amounts⟩
  rw [LaneCashSplit.factor]
  simp only [Bind.bind,SolanaM.bind,run,LaneCashWordsImage.run]
  <;> rfl

end Program.LaneCashPayment
