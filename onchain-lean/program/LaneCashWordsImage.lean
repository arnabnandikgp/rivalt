import LaneCashWords

namespace Program.LaneCashWordsImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashDebt (used charge dust)
open CollectCharge (billed)
open WideMemory (value Fits Apart Stored)
open LaneCashGap (gap)
variable {s t u : SvmState} {ctx fraction : Ptr} {d : Nat}

open LaneCashWords (Bill)
open LaneCashSplit (take)

def store (s : SvmState) (ctx : Ptr) (bill : Bill) :=
  (s.writeU64 (ctx+144) bill.atoms).writeU64 (ctx+464) bill.left

def apply (s : SvmState) (ctx n f : Ptr) :=
  let g := s.readU64 (ctx+224)
  let b := LaneCashWords.split n g f
  let u := store s ctx b
  if g == 0 then u
  else if 1000000000000-g ≤ f then WideMemory.put u (ctx+224) 0 0
  else u.writeU64 (ctx+224) b.extra

theorem run (s : SvmState) (ctx n f : Ptr) : take ctx n f s = .ok () (apply s ctx n f) := by
  simp only [take,apply,LaneCashWords.split,store,WideMemory.put,Wide.set,Bind.bind,SolanaM.bind,
    loadU64,rawLoadU64,storeU64,UInt64.add_zero,ge_iff_le]
  split <;> (try split) <;> rfl

theorem lowWord (s : SvmState) (p n : Ptr) (fit : Fits p) (zero : s.readU64 (p+8) = 0) :
    Stored s (s.writeU64 p n) p n.toNat := by
  unfold Fits at fit
  have y : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  refine ⟨?_,?_,rfl,wordTrace _ _ _⟩
  · have same : (s.writeU64 p n).readU64 (p+8) = s.readU64 (p+8) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j lo hi =>
        MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega))
    simp [value,WideValue.join,same,zero]
  · intro j off
    unfold WideMemory.Outside inSpanNat at off
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem image (s : SvmState) (ctx n f : Ptr)
    (zero : s.readU64 (ctx+224+8) = 0) (room : ctx.toNat+472 ≤ 2^64) :
    let g := s.readU64 (ctx+224)
    let b := LaneCashWords.split n g f
    Stored (store s ctx b) (apply s ctx n f) (ctx+224) b.extra.toNat := by
  have a : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have x : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k:=224) (by omega)
  have y : (ctx+224+8).toNat = (ctx+224).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have z : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  let g := s.readU64 (ctx+224)
  let b := LaneCashWords.split n g f
  let u := store s ctx b
  have keep (j : Ptr) (lo : (ctx+224).toNat ≤ j.toNat) (hi : j.toNat < (ctx+224).toNat+16) :
      u.mem j = s.mem j := by
    unfold u store
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
  have high : u.readU64 (ctx+224+8) = 0 :=
    (MemBytes.readU64_of_mem_eq (by omega) (fun j lo hi => keep j (by omega) (by omega))).trans zero
  have low : u.readU64 (ctx+224) = g :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo hi => keep j (by omega) (by omega))
  change Stored u (apply s ctx n f) (ctx+224) b.extra.toNat
  by_cases no : g = 0
  · rw [apply,ite_eq_left (beq_iff_eq.mpr no)]
    refine ⟨?_,fun _ _ => rfl,rfl,rfl⟩
    change value u (ctx+224) = _
    simp [value,WideValue.join,high,low,b,LaneCashWords.split,no]
  by_cases yes : 1000000000000-g ≤ f
  · rw [apply,ite_eq_right (by exact fun e => no (beq_iff_eq.mp e)),ite_eq_left yes]
    have h := (WideMemory.set u (ctx+224) 0 0 (by unfold Fits;omega)).2
    have eq : b.extra.toNat = WideValue.join 0 0 := by simp [b,LaneCashWords.split,no,yes,WideValue.join]
    rw [eq]; exact h
  rw [apply,ite_eq_right (by exact fun e => no (beq_iff_eq.mp e)),ite_eq_right yes]
  exact lowWord u (ctx+224) b.extra (by unfold Fits;omega) high

end Program.LaneCashWordsImage
