import BankReleaseLocation

namespace Program.BankReleaseIndexed
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {loc : Venue.Tick.Location} {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

def endState (w : SvmState) (ctx acc : Ptr) :=
  w.writeU64 (ctx+416) (AccountView.dataPtr acc)

theorem carried (f : TickMemberFrame.Frame u z (ctx+240) 96)
    (space : ctx.toNat+432 ≤ 2^64)
    (eff : CollectView.Effect z w' ctx 240) (acc : Ptr) :
    Kept u (endState w' ctx acc) ctx 336 := by
  have pos : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k := 416) (by omega)
  have east : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have lv := f.level
  have lw := eff.level
  have high : (endState w' ctx acc).stackSp = w'.stackSp := rfl
  refine ⟨by rw [high];omega,eff.trace.trans f.quiet,?_⟩
  intro j ge mask member
  exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
    ((eff.keep j (by omega) mask).trans (f.keep _ ge (by omega)))

theorem indexed (input : Member u p xs ctx a v) (ok : Allowed a v) (live : Active a v)
    (made : make p xs ctx a u = .ok () z)
    (visit : TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240)
      e a.exec a.risk (location a v) tail visits page)
    (sel : RiskWire.lookup tail page = some raw) (sz : raw.data.length = 4393)
    (window : ∀ acc, GovernInput.Image (CollectTable.input (saved z ctx (recAt p xs))) acc raw →
      acc.toNat+4481 < 2^64) (room : 336 ≤ u.stackSp.toNat) :
    ∃ acc y, GovernInput.Image (CollectTable.input y) acc raw ∧
      CollectView.View y ctx tail (page :: visits) ∧ Kept u (endState y ctx acc) ctx 336 ∧
      ∀ post, old p xs ctx u = .ok () post ↔ Matches a.exec (location a v) ∧
        TickOldCell.prior e a.exec a.risk (location a v) tail raw v.leg.q
          (Wire.read a.exec.data 100 8) ∧ post = endState y ctx acc := by
  obtain ⟨acc,y,data,tab,eff,res⟩ := TickPriorReceipt.indexed input.inputs made
    ((current input).mpr ok.2.2) live visit sel sz window room
  have im := built input made
  obtain ⟨f,atOld⟩ := fields im live
  have high := input.inputs.endRec
  have sep := input.inputs.sep
  have space : ctx.toNat+432 ≤ 2^64 := by omega
  have kept := (generation f space (recAt p xs) atOld).1
  refine ⟨acc,y,data,tab,carried kept space eff acc,?_⟩
  intro post
  exact (res post).trans (and_congr (sameRecord input im) Iff.rfl)

end Program.BankReleaseIndexed
