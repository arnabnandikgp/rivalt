import LaneCashMissing

namespace Program.LaneCashInspect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open Portfolio (Row)
open CollectSelected (Accepted Found locate inspect)
open AccountView (dataPtr)
open CollectSequence (bind refused)
open LaneCashOracle (mid names row)
open CollectPath (Valid)
open CollectRiskFind (Located)
open LaneCashSite (Site)
open LaneCashProbe (reject)
open LaneCashMissing (Usable Denied)
variable {s t : SvmState} {ctx ip risk : Ptr} {e : Env} {a : Accounts} {x : Row} {rows : List Raw}
    {older ks : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}

structure Records (s t : SvmState) (ctx ip : Ptr) (rows : List Raw) (older : List Key)
    (e : Env) (a : Accounts) (keys : RiskWire.Keys) (f : Found) (st price : Raw) : Prop where
  site : Site s ctx ip rows older e a keys
  state : RiskWire.lookup rows keys.state = some st
  risk : RiskWire.lookup rows keys.risk = some price
  valid : Valid e st keys.market
  found : Located s t ctx (ip+53) f keys rows older st price
  image : CollectSelected.Input t ctx (ip+53) f e a.domain.account.key keys.market st price (mid a)

structure Selected (s t : SvmState) (ctx ip : Ptr) (rows : List Raw) (older : List Key)
    (e : Env) (a : Accounts) (keys : RiskWire.Keys) (f : Found) (st price : Raw) : Prop where
  records : Records s t ctx ip rows older e a keys f st price
  ok : Usable e a rows (row a price) (names keys)
  op : Collect.snapshot ctx (ip+53) s = .ok (dataPtr f.risk) t

variable (h : Records s t ctx ip rows older e a keys f st price)
include h

theorem necessary (ok : Usable e a rows x ks) :
    Accepted e a.domain.account.key keys.market st price (mid a) ∧ ActivateBounds.Valid price := by
  obtain ⟨_,checked,_,rfl,_⟩ := (LaneCashOracle.host h.site.derived h.state h.risk).mp ok.1
  exact ⟨checked,(LaneCashOracle.rates ..).mpr ok.2⟩

theorem decideRow (canonical : byte price 242 ≤ 1) :
    Selected s t ctx ip rows older e a keys f st price ∨ Denied s ctx ip e a rows := by
  have found := h.found.op
  have check := CollectSelected.checked h.image
  by_cases accept : Accepted e a.domain.account.key keys.market st price (mid a)
  · have hit := (check _ t).mpr ⟨accept,rfl,rfl⟩
    have load : CollectWalk.resolve ctx (ip+53) s = .ok (dataPtr f.risk) t := by
      rw [CollectSelected.split,bind found,hit]
    have test := CollectRates.checked h.image.image.bytes h.image.size t
    by_cases rates : ActivateBounds.Valid price
    · exact Or.inl ⟨h,⟨(LaneCashOracle.host h.site.derived h.state h.risk).mpr
        ⟨h.valid,accept,canonical,rfl,rfl⟩,(LaneCashOracle.rates ..).mp rates⟩,
        (CollectConnect.snapshot ..).mpr ⟨load,test.mpr ⟨rates,rfl⟩⟩⟩
    · obtain ⟨code,err⟩ := reject (s:=t) (LaneCashProbe.rates (dataPtr f.risk))
        (fun x op => by cases x;exact rates (test.mp op).1)
      refine Or.inr ⟨?_,code,t,?_,h.found.effect.trace⟩
      · rintro ⟨_,_,ok⟩;exact rates (necessary h ok).2
      · rw [CollectWalk.snapshot,bind load,refused err]
  · obtain ⟨code,err⟩ := reject (s:=t) (LaneCashProbe.inspectRisk ctx (ip+53) f)
      (fun x op => accept ((check x t).mp op).1)
    refine Or.inr ⟨?_,code,t,?_,h.found.effect.trace⟩
    · rintro ⟨_,_,ok⟩;exact accept (necessary h ok).1
    · rw [CollectWalk.snapshot,CollectSelected.split,refused (show
        (locate ctx (ip+53) >>= inspect ctx (ip+53)) s = .err code t by rw [bind found,err])]

end Program.LaneCashInspect
