import AdlPermitRule
import AdlPermitNet

namespace Program.AdlPermitPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitExposure (equity)
open MarketReservesRule (price)
variable {b : Bundle} {rt : Runtime} {msg ev : Bytes} {k : UInt8} {out rest : List Row} {slot : UInt64}

abbrev admitCase (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle)
    (rest : List Row) (k : UInt8) :=
  selected msg ∧ distinct b ∧ header rt b ∧ proposed rt msg b k ∧ approved rt slot msg b rest

theorem attempted : attempt rt slot msg (rows b rest) = some (out,ev) ↔
    ∃ k, admitCase rt slot msg b rest k ∧ out = rows (output rt msg b k) rest ∧ ev = event msg b := by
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
    (permit msg b k).length = 208 ∧
      (event msg b).length = (if named msg then 270 else 238) := by
  have m := h.2.2.1.1.2.2.2.1.2.2.1
  have e := h.2.2.1.2.1.1.2.2.1
  have ip := h.2.2.1.2.1.2.2.2.1.2.2.1
  have risk := h.2.2.1.1.2.2.2.2.2.1.2.2.1
  obtain ⟨len,option⟩ := h.2.2.2.2.2.1
  have enough : named msg = true → 121 ≤ msg.length := by
    rcases option with z|⟨_,l⟩
    · simp [named,z]
    · exact fun _ => l
  simp only [permit,event,optionBytes,address,mid,field,asBytes,List.length_append,
    Wire.width,List.length_drop,List.length_take,List.length_cons,List.length_nil]
  by_cases has : named msg = true
  · have := enough has
    simp [has] <;> omega
  · simp [has,Creation.zeros] <;> omega

theorem funded (h : proposed rt msg b k) (rate : 336 * rt.rate < 2^64) :
    let after := output rt msg b k
    after.g.funds.toNat + after.dst.funds.toNat = b.g.funds.toNat + b.dst.funds.toNat ∧
    after.dst.funds.toNat = max b.dst.funds.toNat (336 * rt.rate) ∧
    after.dst.raw.data = permit msg b k ∧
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
    word b.ip.raw 129 = word b.e.raw 94 ∧ word b.e.raw 54 = word b.risk.raw 214 ∧
    word b.e.raw 46 = word b.risk.raw 222 ∧ linked b.e b.ip 62 := by
  obtain ⟨now,eq⟩ := time
  obtain ⟨⟨_,_,det,src,_⟩,_,sc,_,valid,leg,cash,_,_,neg⟩ := h
  rw [eq,TradeDecision.valid] at valid
  have limits := valid.2.2.2.2.2.2.2.2.2
  have cap := (AdlPermitNet.range leg limits cash).1
  exact ⟨by omega,by omega,sc.2.2.2.2.2.2.1,det.2.2.2.2.2.2,det.2.2.2.2.2.1,src.2.2⟩

theorem rollback (charge : price rt b.dst 208 ≤ b.g.funds.toNat) :
    let after := output rt msg b k
    settle rt (rows b rest) (rows after rest) = none ↔
      0 < price rt b.dst 208 ∧ price rt b.dst 208 < b.g.funds.toNat ∧
      b.g.funds.toNat - price rt b.dst 208 < 128 * rt.rate := by
  have := b.g.funds.toNat_lt
  have cap : b.g.funds.toNat - price rt b.dst 208 < 2^64 := by omega
  simp only [settle,rows,output,Bind.bind,guard,← UInt64.toNat_inj,UInt64.toNat_zero,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt cap]
  split <;> simp <;> omega

end Program.AdlPermitPlan
