import FundLimits

namespace Program.FundBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec FundScratch

def ordered (p : Ptr) : SolanaM Unit := do
  SolanaM.require (!(← Wide.less (p+16) p) && !(← Wide.less (p+32) (p+16)) &&
    !(← Wide.less (p+48) (p+32))) 6029

def book (p q ix lots bps : Ptr) : SolanaM Unit := do
  Wide.product (p+16) (← loadU64 ix 120) 1000000
  Wide.product (p+32) (← loadU64 ix 128) 1000000
  Wide.set p lots 0
  Wide.product (p+48) 1000000000000000 lots
  ordered p
  FundLimits.limits p q bps

variable {s t : SvmState} {p q bps ix lots : Ptr} {x : Depth}

theorem order (r : FundLimits.Prices s p q x)
    (qty : value s p = x.lots) (max : value s (p+48) = limit * x.lots) :
    Spec s (ordered p) (Ordered x) (fun t => t = s) := by
  have eq (u : SvmState) : ordered p s = .ok () u ↔ Ordered x ∧ u = s := by
    simp only [ordered,Bind.bind,SolanaM.bind,WideOperation.less,qty,max,r.b,r.a]
    rw [require_ok_iff]
    simp [Ordered,and_assoc]
  exact ⟨fun h => ⟨s,(eq s).mpr ⟨h,rfl⟩⟩,fun h => (eq _).mp h⟩

structure Quotes (s : SvmState) (ix : Ptr) (x : Depth) : Prop where
  sell : (s.readU64 (ix+120)).toNat = x.sell
  buy : (s.readU64 (ix+128)).toNat = x.buy
  room : ix.toNat+168 ≤ 2^64

theorem Quotes.after {n : Nat} (a : Quotes s ix x) (h : Tail s t n)
    (above : n ≤ ix.toNat) : Quotes t ix x := by
  have l := a.room
  have same (i : Nat) (small : i ≤ 160) :
      t.readU64 (ix+UInt64.ofNat i) = s.readU64 (ix+UInt64.ofNat i) := by
    have pos := u64_add_ofNat_toNat_noWrap (a := ix) (k := i) (by omega)
    exact h.word (by omega) (by omega)
  exact ⟨(congrArg UInt64.toNat (same 120 (by decide))).trans a.sell,
    (congrArg UInt64.toNat (same 128 (by decide))).trans a.buy,l⟩

theorem run (h : Layout p q) (read : Quotes s ix x) (above : q.toNat+48 ≤ ix.toNat)
    (m : value s (q+32) = mid x) (l : lots.toNat = x.lots) (k : bps.toNat = x.deviation)
    (f : Fields x) (minimal : Minimal x) :
    Spec s (book p q ix lots bps) (Ordered x ∧ Within x)
      (fun t => FundRate.Output s t q (result x)) := by
  obtain ⟨u,one,sell⟩ := WideOperation.product s (h.fit 1) (s.readU64 (ix+120)) 1000000
  rw [read.sell] at sell
  have a := stored sell (h.below 1)
  obtain ⟨v,two,buy⟩ := WideOperation.product u (h.fit 2) (u.readU64 (ix+128)) 1000000
  rw [(read.after a above).buy] at buy
  obtain ⟨w,three,qty⟩ := WideOperation.set v (h.fit 0) lots 0
  obtain ⟨y,four,cap⟩ := WideOperation.product w (h.fit 3) 1000000000000000 lots
  rw [l] at cap
  have r : FundLimits.Prices y p q x := by
    apply FundLimits.Prices.after _ h 3 cap
    apply FundLimits.Prices.after _ h 0 qty
    refine ⟨(buy.other (h.fit 8) (h.sep 2 8)).trans ((sell.other (h.fit 8) (h.sep 1 8)).trans m),
      (buy.other (h.fit 1) (h.sep 2 1)).trans sell.eq,buy.eq⟩
  have qtyEq : value y p = x.lots := by
    have qty' : value w p = lots.toNat := by
      have e := qty.eq
      simp [WideValue.join] at e
      exact e
    exact (cap.other (h.fit 0) (h.sep 3 0)).trans (qty'.trans l)
  have keep := a.thenTail ((stored buy (h.below 2)).thenTail ((stored qty (h.below 0)).thenTail
    (stored cap (h.below 3))))
  have ready := (order r qtyEq cap.eq).seq (next := FundLimits.limits p q bps)
    (G := fun t => FundRate.Output y t q (result x)) (Q := Within x)
    (by rintro _ o rfl;exact FundLimits.run h r k f minimal o)
  have last := ready.map (G := fun t => FundRate.Output s t q (result x))
    Iff.rfl (fun _ _ post => post.start keep)
  unfold book
  apply wordThen
  apply FundSpec.skip one
  apply wordThen
  apply FundSpec.skip two
  apply FundSpec.skip three
  apply FundSpec.skip four
  exact last

end Program.FundBook
