import BankCashTerms

namespace Program.BankCashDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms

variable (h : Contract s p xs len r keys w)
include h

theorem committed (cnt : xs.length = 9) (direct : CashWitness.Direct (dataRows s p xs).m w)
    (ok : CashSigned.entry p s = .ok () post) :
    Request s p xs len r keys w ∧ Output s post p xs len r w := by
  obtain ⟨fit,wide,t,pre⟩ := passed h.wire h.selector ok
  have sh := checked h.wire (by have := h.room;omega) fit.1 pre
  obtain ⟨u,test,step⟩ := (BankCashDirect.route h.toProfile cnt wide sh direct).mp ok
  have yes := (admission h.toProfile fit.1 sh).iff.mp ⟨_,test⟩
  have ord := ordinary h.toProfile fit.1 sh yes
  obtain ⟨rec,auth⟩ := (CashProjection.authorized r ord).mp yes
  obtain ⟨out,done,eff⟩ := ((applied fit.1 sh h test).committed step).2
  have v : CashHost.Valid r (dataRows s p xs) (units s p xs len) s.slot w out := ⟨rec,auth,done⟩
  have a := terms v ord
  have all := (BankAlias.distinct h.canonical).mp (fun i hi => original sh (by omega))
  exact ⟨⟨cnt,wide,sh,all,direct,out,a⟩,BankCashImage.preserve h.toProfile cnt sh eff,
    out,a,CashEntry.conserved a.2.2.2.2,eff,BankCashImage.postRows h.toProfile cnt sh eff,
    CashHost.output (BankCashWire.request h.selector wide) direct v⟩

theorem accepts (req : Request s p xs len r keys w) :
    ∃ post, CashSigned.entry p s = .ok () post := by
  obtain ⟨cnt,wide,sh,_,direct,out,a⟩ := req
  have im := linked h.toProfile (by omega) sh
  have ord : CashProjection.Ordinary (dataRows s p xs) :=
    ⟨BankCashView.distinct h.toProfile (by omega) sh,a.1,a.2.1,im.l.dataAccount⟩
  have v := valid a s.slot
  have yes := (CashProjection.authorized r ord).mpr ⟨v.1,v.2.1⟩
  obtain ⟨u,test⟩ := (admission h.toProfile (by omega) sh).iff.mpr yes
  obtain ⟨post,step⟩ := (applied (by omega) sh h test).complete ⟨out,v.2.2⟩
  exact ⟨post,(BankCashDirect.route h.toProfile cnt wide sh direct).mpr ⟨u,test,step⟩⟩

end Program.BankCashDecision
