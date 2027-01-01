import DefaultPendingFields
import AdlPermitNet

namespace Program.DefaultPendingPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open AdlPermitExposure (equity)
open MarketReservesRule (price)
variable {b : Bundle} {rt : Runtime} {msg ev : Bytes} {k : UInt8} {out rest : List Row} {slot : UInt64}

abbrev admitCase (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle)
    (rest : List Row) (k : UInt8) :=
  selected msg ∧ distinct b ∧ header rt b ∧ proposed rt msg b k ∧ approved rt slot msg b rest

theorem attempted : attempt rt slot msg (rows b rest) = some (out,ev) ↔
    ∃ k, admitCase rt slot msg b rest k ∧ out = rows (output rt slot b k) rest ∧ ev = event b := by
  simp only [attempt,rows,Bind.bind,Option.bind_eq_some_iff,guard]
  constructor
  · rintro ⟨_,initial,⟨x,n⟩,find,_,req,_,ready,effect⟩
    split at initial
    · rename_i base
      split at req
      · rename_i valid
        split at ready
        · rename_i ok
          cases effect
          exact ⟨n,⟨base.1,base.2.1,base.2.2,valid,ok⟩,rfl,rfl⟩
        · contradiction
      · contradiction
    · contradiction
  · rintro ⟨n,⟨sel,dis,h,req,ok⟩,rfl,rfl⟩
    exact ⟨(),ite_eq_left ⟨sel,dis,h⟩,_,req.1,(),ite_eq_left req,(),ite_eq_left ok,rfl⟩

theorem size (h : admitCase rt slot msg b rest k) :
    (evidence slot b k).length = 198 ∧ (event b).length = 149 ∧
    (updated b.risk.raw).length = b.risk.raw.data.length := by
  have w := DefaultPendingFields.width h.2.2.1
  have := w.m
  have := w.ip
  have := w.risk
  have := w.r
  simp only [evidence,event,amount,incident,mark,sequence,updated,address,mid,field,asBytes,
    List.length_append,Wire.width,List.length_drop,List.length_take,List.length_cons,List.length_nil]
  omega

theorem funded (h : proposed rt msg b k) (rate : 326 * rt.rate < 2^64) :
    let after := output rt slot b k
    after.g.funds.toNat + after.dst.funds.toNat = b.g.funds.toNat + b.dst.funds.toNat ∧
    after.dst.funds.toNat = max b.dst.funds.toNat (326 * rt.rate) ∧
    after.dst.raw.data = evidence slot b k ∧
    after.dst.raw.account.program = rt.env.program ∧
    after.dst.raw.account.key = b.dst.raw.account.key := by
  have cap := h.2.2
  have := b.g.funds.toNat_lt
  have := b.dst.funds.toNat_lt
  simp only [output,MarketReservesRule.created,price,UInt64.toNat_ofNat'] at cap ⊢
  refine ⟨?_,?_,by simp⟩ <;> omega

theorem deficit (h : approved rt slot msg b rest)
    (time : ∃ now : UInt64, rt.now = now.toBitVec.toInt) :
    0 < (-equity b.ip.raw b.risk.raw).toNat ∧
    (-equity b.ip.raw b.risk.raw).toNat < 2^127 ∧
    preview msg b.risk.raw := by
  obtain ⟨now,eq⟩ := time
  obtain ⟨_,_,_,⟨valid,leg,cash,_,_,neg⟩,ok⟩ := h
  rw [eq,TradeDecision.valid] at valid
  have limits := valid.2.2.2.2.2.2.2.2.2
  have cap := (AdlPermitNet.range leg limits cash).1
  exact ⟨by omega,by omega,ok⟩

theorem rollback (charge : price rt b.dst 198 ≤ b.g.funds.toNat) :
    let after := output rt slot b k
    settle rt (rows b rest) (rows after rest) = none ↔
      0 < price rt b.dst 198 ∧ price rt b.dst 198 < b.g.funds.toNat ∧
      b.g.funds.toNat - price rt b.dst 198 < 128 * rt.rate := by
  have := b.g.funds.toNat_lt
  have cap : b.g.funds.toNat - price rt b.dst 198 < 2^64 := by omega
  simp only [settle,rows,output,Bind.bind,guard,← UInt64.toNat_inj,UInt64.toNat_zero,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt cap]
  split <;> simp <;> omega

end Program.DefaultPendingPlan
