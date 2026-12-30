import BankDepthLimits

namespace Program.BankDepthBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundDepth FundScratch BankGuarded
variable {ix target price lots bps : Ptr} {bookData : Depth}
open FundBook

theorem guard (p : Ptr) : Only 6029 (FundBook.ordered p) := by
  unfold FundBook.ordered
  iterate 3
    apply BankFundOutcome.bind
    · intro _ _ _ bad;contradiction
    intro
  exact gate _ _

theorem run (h : Layout p q) (read : Quotes s ix bookData) (above : q.toNat+48 ≤ ix.toNat)
    (m : value s (q+32) = mid bookData) (l : lots.toNat = bookData.lots) (k : bps.toNat = bookData.deviation)
    (f : Fields bookData) (minimal : Minimal bookData) :
    AtState s (book p q ix lots bps) 6029 := by
  obtain ⟨u,one,sell⟩ := WideOperation.product s (h.fit 1) (s.readU64 (ix+120)) 1000000
  rw [read.sell] at sell
  have a := stored sell (h.below 1)
  obtain ⟨v,two,buy⟩ := WideOperation.product u (h.fit 2) (u.readU64 (ix+128)) 1000000
  rw [(read.after a above).buy] at buy
  obtain ⟨w,three,qty⟩ := WideOperation.set v (h.fit 0) lots 0
  obtain ⟨y,four,cap⟩ := WideOperation.product w (h.fit 3) 1000000000000000 lots
  rw [l] at cap
  have r : FundLimits.Prices y p q bookData := by
    apply FundLimits.Prices.after _ h 3 cap
    apply FundLimits.Prices.after _ h 0 qty
    refine ⟨(buy.other (h.fit 8) (h.sep 2 8)).trans ((sell.other (h.fit 8) (h.sep 1 8)).trans m),
      (buy.other (h.fit 1) (h.sep 2 1)).trans sell.eq,buy.eq⟩
  have qtyEq : value y p = bookData.lots := by
    have qty' : value w p = lots.toNat := by
      have e := qty.eq
      simp [WideValue.join] at e
      exact e
    exact (cap.other (h.fit 0) (h.sep 3 0)).trans (qty'.trans l)
  unfold book
  apply afterWord
  apply afterRead one
  apply afterWord
  apply afterRead two
  apply afterRead three
  apply afterRead four
  apply afterGuard (order r qtyEq cap.eq) (guard _)
  rintro _ o rfl
  exact BankDepthLimits.run h r k f minimal o

end Program.BankDepthBook
