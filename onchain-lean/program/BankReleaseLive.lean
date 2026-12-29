import BankReleaseOff

namespace Program.BankReleaseLive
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

def location (a : Accounts) (v : Portfolio.Row) :=
  TickPriorPage.location a.pos v (stride a)

theorem fields (im : BankReleaseClass.Image u z ctx a v) (live : Active a v) :
    TickMemberFrame.Frame u z (ctx+240) 96 ∧
    BytesAt z (ctx+240) (locationBytes (location a v)) := by
  have data := im.2
  simp only [live.1,Bool.false_eq_true,ite_false,ite_eq_right live.2] at data
  exact ⟨data.1,data.2.2⟩

theorem range (ok : Allowed a v) (live : Active a v) :
    TickLocate.valid (location a v) := by
  rcases ok.2.1 with enabled|flat|valid
  · rw [live.1] at enabled;contradiction
  · exact (live.2 flat).elim
  exact valid

theorem generation (f : TickMemberFrame.Frame u z (ctx+240) 96)
    (space : ctx.toNat+432 ≤ 2^64) (rec : Ptr)
    (atOld : BytesAt z (ctx+240) (locationBytes loc)) :
    TickMemberFrame.Frame u (saved z ctx rec) (ctx+240) 96 ∧
    BytesAt (saved z ctx rec) (ctx+240) (locationBytes loc) := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  refine ⟨⟨f.level,f.quiet,?_⟩,?_⟩
  · intro j ge out
    exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans (f.keep _ ge out)
  · apply FundEvent.move atOld
    intro j ge lt
    rw [TickLocationImage.length] at lt
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem table (f : TickMemberFrame.Frame u z (ctx+240) 96)
    (tab : CollectView.View u ctx tail visits) (space : ctx.toNat+432 ≤ 0x400000000) :
    CollectView.View z ctx tail visits ∧ z.readU64 ctx = u.readU64 ctx ∧ CollectSearch.Stable u z := by
  have lo := tab.lo
  have ptr : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have dep := f.level
  have stable : CollectSearch.Stable u z :=
    fun j ge => f.keep j (by omega) (.inr (by omega))
  have word (j : Ptr) (le : j.toNat ≤ 152) :
      z.readU64 (ctx+j) = u.readU64 (ctx+j) := by
    have off : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun l a b => f.keep l (by omega) (.inl (by omega)))
  have pid := word 0 (by decide)
  rw [UInt64.add_zero] at pid
  refine ⟨⟨by omega,tab.hi,?_,?_,tab.cap,tab.distinct,?_,tab.known⟩,pid,stable⟩
  · rw [word 152 (by decide)];exact CollectTable.unchanged stable tab.tab
  · rw [word 24 (by decide)];exact tab.size
  · rw [word 32 (by decide)];exact tab.tracked

end Program.BankReleaseLive
