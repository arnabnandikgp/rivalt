import LaneCashSnapshot
import BankReleaseWindow

namespace Program.LaneCashTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money policy)
open LaneCashOracle (row)
open LaneCashInspect (Selected)
open Governance (Env)
open AccountView (dataPtr)
open CollectSelected (Found)
variable {s t : SvmState} {ctx ip l b : Ptr} {e : Env} {a : Accounts} {rows : List Raw}
    {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}

structure Reads (s : SvmState) (ctx ip l b : Ptr) (a : Accounts) : Prop where
  empty : WideMemory.value s (ctx+112) = 0
  lane : BytesAt s l a.lane.data
  lots : 158 ≤ a.lane.data.length
  above : 0x400000000 ≤ l.toNat
  budget : BytesAt s b a.budget.data
  stress : 52 ≤ a.budget.data.length
  high : 0x400000000 ≤ b.toNat
  cap : LaneCashHealth.funded (money a).cash (money a).fraction
  valid : Portfolio.validLeg (Venue.Release.leg a.position)

theorem priceWord {risk : Ptr} (im : BytesAt t risk price.data) (len : price.data.length = 243)
    (valid : ActivateBounds.Valid price) (a : Accounts) :
    (t.readU64 (risk+135)).toNat = CollectContribution.price (row a price) := by
  have eq : RiskWire.signed price.data 135 16 = ActivateProof.pair (t.readU64 (risk+135))
      (t.readU64 (risk+143)) := ActivateBounds.signed im 135 (by omega)
  have hi := ((CollectRates.price _ _).mpr ⟨eq ▸ valid.1,eq ▸ valid.2.1⟩).2.2
  simp only [CollectContribution.price,row,eq,hi,ActivateProof.pair,UInt64.toNat_zero,
    Portfolio.quantum]
  split <;> omega

theorem inputs (sel : Selected s t ctx ip rows older e a keys f st price)
    (h : Reads s ctx ip l b a) (low : ctx.toNat+472 ≤ 0x400000000)
    (room : 304 ≤ s.stackSp.toNat) :
    LaneCashExit.Terms t ctx ip l b (dataPtr f.risk) (row a price) (policy a) (money a) := by
  have site := sel.records.site
  have found := sel.records.found
  have view := site.view
  have effect := found.effect
  have dep := effect.level
  have start := view.lo
  have above := effect.above start view.hi
  have pos := FundEvent.move site.position (t:=t)
    (fun j ge _ => above _ (Nat.le_trans site.above ge))
  have lane := FundEvent.move h.lane (t:=t) (fun j ge _ => above _ (Nat.le_trans h.above ge))
  have budget := FundEvent.move h.budget (t:=t) (fun j ge _ => above _ (Nat.le_trans h.high ge))
  have ps := site.shape.position
  have rs := sel.records.image.size
  have im := sel.records.image.image.bytes
  have valid := (LaneCashOracle.rates a price).mpr sel.ok.2
  have layout : LaneCashValuation.Layout ctx ip (dataPtr f.risk) :=
    ⟨Nat.le_trans low site.above,Nat.le_trans low found.risk.above,
      by rw [← ps];exact pos.fits,by rw [← rs];exact im.fits⟩
  have off : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have old : WideMemory.value t (ctx+112) = 0 :=
    (WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j _ _ => effect.keep j (by omega) (.inr (by omega)))).trans h.empty
  have lots := h.lots
  exact ⟨layout,by omega,found.view.lo,sel.ok.2,h.valid,BankReleaseWindow.leg pos ps,
    FundSigned.decode im 181 (by omega),priceWord im rs valid a,
    by change _ = (read price.data 177 2 : Int).toNat
       rw [Int.toNat_natCast];exact OwnerRead.read16 im 177 (by omega),
    old,read64 lane 142 (by omega),read64 lane 150 (by omega),OwnerRead.read16 budget 50 h.stress,
    read64 pos 45 (by omega),read64 pos 137 (by omega),read64 pos 149 (by omega),h.cap⟩

end Program.LaneCashTerms
