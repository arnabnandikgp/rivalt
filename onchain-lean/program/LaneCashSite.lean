import LaneCashProbe

namespace Program.LaneCashSite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (field Env)
open CollectSelected (Found)
open CollectView (View)
open CollectSequence (Addresses)
open LaneCashOracle (mid names Derived)
open CollectTable (input)
open LaneCashBank (Bank)
open CollectPoolLocator (Layout)
open CollectRiskFind (Located)
variable {s t : SvmState} {ctx ip : Ptr} {e : Env} {a : Accounts} {rows : List Raw}
    {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found} {D : Layout}

structure Site (s : SvmState) (ctx ip : Ptr) (rows : List Raw) (older : List Key)
    (e : Env) (a : Accounts) (keys : RiskWire.Keys) : Prop where
  view : View s ctx rows older
  room : 192 ≤ s.stackSp.toNat
  id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  domain : Address.Stored (input s) (AccountView.keyPtr (s.readU64 (ctx+8))) a.domain.account.key
  time : ObserveTime.Values s (ctx+40) e.clock
  position : BytesAt s ip a.position.data
  above : 0x400000000 ≤ ip.toNat
  shape : LaneCashProvisional.Shape a
  derived : Derived e a keys
  answers : Addresses s ctx (ip+53) keys

theorem readMarket (h : LaneCashProvisional.Shape a) (im : BytesAt s ip a.position.data) :
    s.readU32 (ip+53) = mid a := by
  have marketEq := h.market
  rw [mid,← marketEq]
  have read : (s.readU32 (ip+53)).toNat = decode (field a.position 53 4) :=
    read32 im 53 (by rw [h.position];decide)
  rw [← read,UInt32.ofNat_toNat]

theorem selection (site : Site s ctx ip rows older e a keys)
    (found : Located s t ctx (ip+53) f keys rows older st price)
    (sl : st.data.length = 51) (rl : price.data.length = 243) :
    CollectSelected.Input t ctx (ip+53) f e a.domain.account.key keys.market st price (mid a) := by
  have v := site.view
  have hi := v.hi
  have lo := v.lo
  have level := found.effect.level
  have stable := found.effect.above lo hi
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have im := FundEvent.move site.position (t:=t) (fun j ge _ =>
    stable _ (Nat.le_trans site.above ge))
  refine ⟨?_,?_,found.market,found.state,sl,CollectTable.image found.risk (by omega),rl,?_,
    readMarket site.shape im⟩
  · rw [found.pid];exact CollectState.high v found.effect site.id
  · rw [found.domain];exact CollectState.high v found.effect site.domain
  · exact site.time.preserved (by omega)
      (fun j _ _ => found.effect.keep j (by omega) (.inr (by omega)))

theorem visits (found : Located s t ctx (ip+53) f keys rows older st price)
    (bank : Bank D s ctx rows older) :
    Bank D t ctx rows (names keys ++ older) := by
  have view := LaneCashLocate.swap found.view
  refine ⟨view,?_,bank.sz,bank.apart,bank.low⟩
  rw [LaneCashMapped.cursorEq bank.view found.effect]
  exact bank.atPtr

end Program.LaneCashSite
