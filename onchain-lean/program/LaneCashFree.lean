import LaneCashExit

namespace Program.LaneCashFree
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}
open LaneCashValuation (Layout weighted)
open LaneCashMove (Funds post)
open LaneCashHealth (funded)
open LaneCashDebt (charge used dust)
open LaneEndCredit (unit limit)
variable {m : Funds} {n : Ptr}
open LaneCashSettlement (Source)
open LaneCashCollected (Position)

open LaneCashExit (eligible Terms)
open LaneCashMove (release)
variable {l b ma : Ptr} {w : Funds}

def check (ctx ma ip l b n : Ptr) : SolanaM (Ptr × Ptr) := do
  let cash ← LaneCashRisk.prepare ctx ip l b n
  let free ← loadU64 ma 83
  SolanaM.require (free <= 1000000000000000-n) 6009
  return (cash,free+n)

theorem rule (cap : funded m.cash m.fraction) :
    release m n.toNat x p = some w ↔ eligible m x p n ∧ m.free+n.toNat ≤ limit ∧
      w = post m (due x).toNat n.toNat := by
  rw [LaneCashMove.outgoing]
  constructor
  · rintro ⟨pos,lots,_,ok,ex,free,healthy,rfl⟩
    have low := ((LaneCashHealth.eligibility _ _ _ _).mp healthy).2.1
    exact ⟨⟨⟨pos,lots,low⟩,ok,ex,healthy⟩,free,rfl⟩
  · rintro ⟨⟨⟨pos,lots,_⟩,ok,ex,healthy⟩,free,rfl⟩
    exact ⟨pos,lots,cap,ok,ex,free,healthy,rfl⟩

theorem word (n free : Ptr) (h : free.toNat = m.free) (cap : funded m.cash m.fraction)
    (ok : eligible m x p n) :
    (free ≤ 1000000000000000-n ↔ m.free+n.toNat ≤ limit) ∧
    (free ≤ 1000000000000000-n → (free+n).toNat = m.free+n.toNat) := by
  have hi := ((LaneCashHealth.funded_iff _ _).mp cap).1
  have enough := ok.2.2.1
  have hn : n ≤ 1000000000000000 := UInt64.le_iff_toNat_le.mpr (show n.toNat ≤ limit by omega)
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ hn,
    show (1000000000000000:Ptr).toNat = limit by rfl,UInt64.toNat_add,h]
  unfold limit at *
  omega

theorem read (out : LaneCashReleased.Output s t ctx x m) (h : s.stackSp.toNat ≤ ctx.toNat)
    (above : ctx.toNat+472 ≤ ma.toNat) (room : ma.toNat+91 ≤ 2^64) :
    t.readU64 (ma+83) = s.readU64 (ma+83) := by
  have a : (ma+83).toNat = ma.toNat+83 := u64_add_ofNat_toNat_noWrap (k:=83) (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega)
    (fun j _ _ => out.keep j (by omega) (by omega) (by omega) (by omega) (by omega))

theorem decision (op : Collect.snapshot ctx (ip+53) s = .ok risk t)
    (h : Terms t ctx ip l b risk x p m) (above : ctx.toNat+472 ≤ ma.toNat)
    (room : ma.toNat+91 ≤ 2^64) (free : (t.readU64 (ma+83)).toNat = m.free) (n : Ptr) :
    (∃ w u, release m n.toNat x p = some w ∧ LaneCashReleased.Output t u ctx x m ∧
      check ctx ma ip l b n s = .ok (UInt64.ofNat w.cash,UInt64.ofNat w.free) u) ∨
    (release m n.toNat x p = none ∧ ∃ u code, traceOf u = traceOf t ∧
      check ctx ma ip l b n s = .err code u ∧ (code = 6012 ∨ code = 6009)) := by
  have none (deny : ¬ (eligible m x p n ∧ m.free+n.toNat ≤ limit)) :
      release m n.toNat x p = none := by
    cases e : release m n.toNat x p with
    | none => rfl
    | some w =>
      obtain ⟨yes,fit,_⟩ := (rule h.cap).mp e
      exact False.elim (deny ⟨yes,fit⟩)
  rcases LaneCashExit.prepare op h n with ⟨yes,u,out,run⟩|⟨no,u,quiet,run⟩
  · have get : loadU64 ma 83 u = .ok (t.readU64 (ma+83)) u := by
      rw [← read out h.below above room];rfl
    obtain ⟨fits,sum⟩ := word n _ free h.cap yes
    by_cases test : t.readU64 (ma+83) ≤ 1000000000000000-n
    · have eq : UInt64.ofNat (m.free+n.toNat) = t.readU64 (ma+83) + n := by
        rw [← sum test,UInt64.ofNat_toNat]
      refine Or.inl ⟨_,u,(rule h.cap).mpr ⟨yes,fits.mp test,rfl⟩,out,?_⟩
      rw [check,CollectSequence.bind run,CollectSequence.bind get,SolanaM.require,
        decide_eq_true test,ite_eq_left rfl]
      change _ = SvmStep.ok (UInt64.ofNat (post m (due x).toNat n.toNat).cash,UInt64.ofNat (m.free+n.toNat)) u
      rw [eq]
      rfl
    · refine Or.inr ⟨none (fun y => test (fits.mpr y.2)),u,6009,out.quiet,?_,Or.inr rfl⟩
      rw [check,CollectSequence.bind run,CollectSequence.bind get,SolanaM.require,
        decide_eq_false test,ite_eq_right (by decide)]
      rfl
  · refine Or.inr ⟨none (fun y => no y.1),u,6012,quiet,?_,Or.inl rfl⟩
    rw [check,CollectSequence.refused run]

end Program.LaneCashFree
