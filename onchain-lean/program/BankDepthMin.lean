import BankDepthBook

namespace Program.BankDepthMin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundDepth FundScratch BankGuarded
variable {ix target price lots bps : Ptr} {bookData : Depth}
open FundMinimum

theorem guard (p q : Ptr) : Only 6029 (FundMinimum.minimal p q) := by
  unfold FundMinimum.minimal
  iterate 2
    apply BankFundOutcome.bind
    · intro _ _ _ bad;contradiction
    intro
  exact gate _ _

theorem run (h : Layout p q) (read : FundBook.Quotes s ix bookData) (above : q.toNat+48 ≤ ix.toNat)
    (f : Fields bookData) (g : target.toNat = bookData.target) (v : price.toNat = bookData.price)
    (l : lots.toNat = bookData.lots) (k : bps.toNat = bookData.deviation) :
    AtState s (depth p q ix target price lots bps) 6029 := by
  have less : (lots-1).toNat = bookData.lots-1 := by
    have pos := f.2.2.2.2.1
    have bound : 1 ≤ lots := UInt64.le_iff_toNat_le.mpr (by rw [l];exact pos)
    rw [UInt64.toNat_sub_of_le lots 1 bound,l];rfl
  obtain ⟨u,one,a⟩ := WideOperation.product s (h.fit 0) target 1000000
  obtain ⟨w,two,m⟩ := WideOperation.product u (h.fit 8) price lots
  obtain ⟨y,three,d⟩ := WideOperation.product w (h.fit 4) price (lots-1)
  rw [g] at a
  rw [v,l] at m
  rw [v,less] at d
  have amount : value y p = bookData.target*1000000 :=
    (d.other (h.fit 0) (h.sep 4 0)).trans ((m.other (h.fit 0) (h.sep 8 0)).trans a.eq)
  have center : value y (q+32) = mid bookData := (d.other (h.fit 8) (h.sep 4 8)).trans m.eq
  have keep := (stored a (h.below 0)).thenTail ((stored m (h.below 8)).thenTail (stored d (h.below 4)))
  unfold depth
  apply afterRead one
  apply afterRead two
  apply afterRead three
  apply afterGuard (checked amount center d.eq) (guard _ _)
  rintro _ ok rfl
  exact BankDepthBook.run h (read.after keep above) above center l k f ok

end Program.BankDepthMin
