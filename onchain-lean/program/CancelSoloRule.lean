import CancelFinishSigned
import LaneCashWidths

namespace Program.CancelSoloRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open CollectSequence (bind refused Addresses)
open CollectView (View Effect)
open CollectSelected (Found locate inspect)
open CollectRiskFind (Located)
open CollectTable (input)
open Portfolio (Row)
variable {s t u v w z : SvmState} {ctx a p risk buf : Ptr} {f : Found} {used : List Key}
    {price st : Raw}

/-- Only one position contributes. The caller binds these rows to the
signed domain and position and the service to their address queries. -/
structure Request where
  env : Governance.Env
  domain : Raw
  position : Raw
  extra : List Raw
  keys : RiskWire.Keys

def mid (r : Request) := UInt32.ofNat (Wire.read r.position.data 53 4)
def cash (r : Request) := word r.position 45
def reserved (r : Request) := word r.position 137
def row (r : Request) (price : Raw) : Row :=
  ⟨mid r,Venue.Release.leg r.position,RiskWire.signed price.data 135 16 * Portfolio.quantum,
    RiskWire.signed price.data 181 16,Wire.read price.data 177 2,Wire.read price.data 179 2⟩

structure Quote (r : Request) (st price : Raw) : Prop where
  state : RiskWire.lookup r.extra r.keys.state = some st
  stateSize : st.data.length = 51
  valid : CollectPath.Valid r.env st r.keys.market
  risk : RiskWire.lookup r.extra r.keys.risk = some price
  width : price.data.length = 243
  market : CollectSelected.Accepted r.env r.domain.account.key r.keys.market st price (mid r)
  rates : ActivateBounds.Valid price

def Trigger (r : Request) (price : Raw) :=
  (cash r).toNat ≤ 10^15 ∧ (reserved r).toNat ≤ (cash r).toNat ∧
    CancelHealth.breach (cash r).toNat [row r price]

def Eligible (r : Request) := ∃ st price, Quote r st price ∧ Trigger r price

structure Site (r : Request) (s : SvmState) (ctx p : Ptr) (used : List Key) : Prop where
  view : View s ctx r.extra used
  room : 192 ≤ s.stackSp.toNat
  id : Address.Stored (input s) (s.readU64 ctx) r.env.runtime.clearing
  domain : Address.Stored (input s) (keyPtr (s.readU64 (ctx+8))) r.domain.account.key
  time : ObserveTime.Values s (ctx+40) r.env.clock
  position : BytesAt s p r.position.data
  above : 0x400000000 ≤ p.toNat
  size : r.position.data.length = 157
  answers : Addresses s ctx (p+53) r.keys

variable {r : Request}

theorem number (h : BytesAt s p r.position.data) (size : r.position.data.length = 157) :
    s.readU32 (p+53) = mid r := by
  have read : (s.readU32 (p+53)).toNat = Wire.read r.position.data 53 4 :=
    read32 h 53 (by omega)
  rw [mid,← read,UInt32.ofNat_toNat]

theorem selection (site : Site r s ctx p used)
    (found : Located s t ctx (p+53) f r.keys r.extra used st price)
    (sl : st.data.length = 51) (rl : price.data.length = 243) :
    CollectSelected.Input t ctx (p+53) f r.env r.domain.account.key r.keys.market st price (mid r) := by
  have hi := site.view.hi
  have lo := site.view.lo
  have level := found.effect.level
  have stable := found.effect.above lo hi
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have im := FundEvent.move site.position (t:=t) (fun j ge _ =>
    stable _ (Nat.le_trans site.above ge))
  refine ⟨?_,?_,found.market,found.state,sl,CollectTable.image found.risk (by omega),rl,?_,
    number im site.size⟩
  · rw [found.pid];exact CollectState.high site.view found.effect site.id
  · rw [found.domain];exact CollectState.high site.view found.effect site.domain
  · exact site.time.preserved (by omega)
      (fun j _ _ => found.effect.keep j (by omega) (.inr (by omega)))

end Program.CancelSoloRule
