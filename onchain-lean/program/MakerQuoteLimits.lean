import MakerQuoteRule

namespace Program.MakerQuoteLimits
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order capacity order base live priced marginal response)
open MakerShape (Limits depth)
variable {b a : Raw} {o : Order} {ix reply : Bytes} {e : MakerRule.Env}

def available (b : Raw) (o : Order) :=
  if o.side = 0 then depth b.data 427 (Wire.read b.data 234 1)
  else depth b.data 235 (Wire.read b.data 233 1)

theorem limit (b : Raw) (o : Order) :
    capacity b.data o ≤ available b o - o.consumed := by
  unfold capacity
  apply Nat.le_trans (Nat.min_le_left _ _)
  unfold available depth base
  split <;> simp_all

theorem requirements (good : MakerQuoteRule.valid b.data o = true) :
    Limits b ∧ 0 < o.lots ∧ o.lots ≤ capacity b.data o ∧
      o.consumed + capacity b.data o ≤ available b o ∧ available b o ≤ 100000000 ∧
      priced (marginal b.data o 0) = true ∧ priced (marginal b.data o (o.lots-1)) = true := by
  simp only [MakerQuoteRule.valid,Bool.and_eq_true,decide_eq_true_eq,MakerShapeCheck.valid] at good
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨shape,_⟩,_⟩,_⟩,_⟩,_⟩,_⟩,positive⟩,cap⟩,first⟩,last⟩ := good
  have bounds := MakerShape.limits (b := b) shape
  have left := limit b o
  refine ⟨bounds,positive,cap,by omega,?_,first,last⟩
  unfold available
  split
  · exact bounds.2.2.1
  · exact bounds.2.1

theorem age (ok : live e ix b a = true) : MakerLifetime.Fresh b a e.slot.toNat e.unix ∧
    Wire.read a.data 50 8 ≠ 0 ∧ Wire.read ix 109 8 = Wire.read b.data 182 8 ∧
    Wire.read a.data 42 8 = Wire.read b.data 182 8 := by
  simp only [live,Bool.and_eq_true,bne_iff_ne,beq_iff_eq,decide_eq_true_eq] at ok
  unfold MakerLifetime.Fresh
  omega

theorem shape (ok : MakerQuoteRule.quote e ix [b,a] = some reply) :
    reply = response ix b a ∧ reply.length = 166 ∧
    MakerLifetime.Fresh b a e.slot.toNat e.unix ∧
    MakerQuoteRule.valid b.data (order ix a) = true := by
  simp [MakerQuoteRule.quote,guard,Option.bind_eq_some_iff,and_assoc] at ok
  obtain ⟨_,size,_,_,_,_,time,good,rfl⟩ := ok
  exact ⟨rfl,by simp [response,MakerInitRule.part,width];omega,(age time).1,good⟩

end Program.MakerQuoteLimits
