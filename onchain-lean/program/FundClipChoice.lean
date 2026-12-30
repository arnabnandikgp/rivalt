import FundScale

namespace Program.FundClipChoice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundClip FundScratch

def choose (p cap : Ptr) : SolanaM Unit := do
  if ← Wide.less (p+32) (p+48) then
    Wide.set p cap 0
    Wide.set (p+16) 10000 0

structure Selected (s t : SvmState) (p : Ptr) (z : Terms) : Prop where
  num : value t p = numerator z
  den : value t (p+16) = rateDen z
  tail : Tail s t (p.toNat+80)

variable {s t : SvmState} {p q cap : Ptr} {z : Terms}

theorem run (l : Layout p q) (input : FundScale.Scaled s t p z)
    (a : cap.toNat = z.cfg.cap) :
    ∃ u, choose p cap t = .ok () u ∧ Selected s u p z := by
  have test : Wide.less (p+32) (p+48) t = .ok (clipped z) t := by
    rw [WideOperation.less,input.cap,input.cmp];rfl
  by_cases clip : clipped z = true
  · obtain ⟨v,op,x⟩ := WideOperation.set t (l.fit 0) cap 0
    obtain ⟨u,put,y⟩ := WideOperation.set v (l.fit 1) 10000 0
    have num : WideValue.join cap 0 = z.cfg.cap := by simp [WideValue.join,a]
    have low : (p+16).toNat+16 ≤ p.toNat+80 := by
      have pos : (p+16).toNat = p.toNat+16 := l.pos 1 (by decide)
      omega
    refine ⟨u,?_,?_,?_,input.tail.thenTail
      ((stored x (by change p.toNat+16 ≤ p.toNat+80;omega)).thenTail (stored y low))⟩
    · unfold choose
      exact (bind_ok_iff ..).mpr ⟨_,_,test,by rw [ite_eq_left clip];exact (bind_ok_iff ..).mpr ⟨(),_,op,put⟩⟩
    · rw [numerator,ite_eq_left clip]
      exact (y.other (l.fit 0) (l.sep 1 0)).trans (x.eq.trans num)
    · rw [rateDen,ite_eq_left clip];exact y.eq
  · refine ⟨t,?_,?_,?_,input.tail⟩
    · unfold choose
      exact (bind_ok_iff ..).mpr ⟨_,_,test,by rw [ite_eq_right clip];rfl⟩
    · rw [numerator,ite_eq_right clip];exact input.mag
    · rw [rateDen,ite_eq_right clip];exact input.hour

end Program.FundClipChoice
