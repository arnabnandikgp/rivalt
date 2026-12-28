import FundBook

namespace Program.FundMinimum
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec FundScratch

def minimal (p q : Ptr) : SolanaM Unit := do
  SolanaM.require (!(← Wide.less (q+32) p) && (← Wide.less (p+64) p)) 6029

def depth (p q ix target price lots bps : Ptr) : SolanaM Unit := do
  Wide.product p target 1000000
  Wide.product (q+32) price lots
  Wide.product (p+64) price (lots-1)
  minimal p q
  FundBook.book p q ix lots bps

variable {s t : SvmState} {p q ix target price lots bps : Ptr} {x : Depth}

theorem checked (a : value s p = x.target*1000000) (m : value s (q+32) = mid x)
    (d : value s (p+64) = x.price*(x.lots-1)) :
    Spec s (minimal p q) (Minimal x) (fun t => t = s) := by
  have eq (u : SvmState) : minimal p q s = .ok () u ↔ Minimal x ∧ u = s := by
    simp only [minimal,Bind.bind,SolanaM.bind,WideOperation.less,a,m,d]
    rw [require_ok_iff]
    simp [Minimal]
  exact ⟨fun h => ⟨s,(eq s).mpr ⟨h,rfl⟩⟩,fun h => (eq _).mp h⟩

theorem run (h : Layout p q) (read : FundBook.Quotes s ix x) (above : q.toNat+48 ≤ ix.toNat)
    (f : Fields x) (g : target.toNat = x.target) (v : price.toNat = x.price)
    (l : lots.toNat = x.lots) (k : bps.toNat = x.deviation) :
    Spec s (depth p q ix target price lots bps) (Minimal x ∧ Ordered x ∧ Within x)
      (fun t => FundRate.Output s t q (result x)) := by
  have less : (lots-1).toNat = x.lots-1 := by
    have pos := f.2.2.2.2.1
    have bound : 1 ≤ lots := UInt64.le_iff_toNat_le.mpr (by rw [l];exact pos)
    rw [UInt64.toNat_sub_of_le lots 1 bound,l];rfl
  obtain ⟨u,one,a⟩ := WideOperation.product s (h.fit 0) target 1000000
  obtain ⟨w,two,m⟩ := WideOperation.product u (h.fit 8) price lots
  obtain ⟨y,three,d⟩ := WideOperation.product w (h.fit 4) price (lots-1)
  rw [g] at a
  rw [v,l] at m
  rw [v,less] at d
  have amount : value y p = x.target*1000000 :=
    (d.other (h.fit 0) (h.sep 4 0)).trans ((m.other (h.fit 0) (h.sep 8 0)).trans a.eq)
  have center : value y (q+32) = mid x := (d.other (h.fit 8) (h.sep 4 8)).trans m.eq
  have keep := (stored a (h.below 0)).thenTail ((stored m (h.below 8)).thenTail (stored d (h.below 4)))
  unfold depth
  apply FundSpec.skip one
  apply FundSpec.skip two
  apply FundSpec.skip three
  apply (checked amount center d.eq).seq
  rintro _ ok rfl
  exact (FundBook.run h (read.after keep above) above center l k f ok).map Iff.rfl
    (fun _ _ post => post.start keep)

end Program.FundMinimum
