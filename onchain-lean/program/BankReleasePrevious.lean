import BankReleasePrior

namespace Program.BankReleasePrevious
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

open BankReleasePrior
open BankReleaseAfter

noncomputable def Cost (a : Accounts) (v : Portfolio.Row) : Nat := if _ : Active a v then 336 else 0

def Indexed (e : Governance.Env) (a : Accounts) (v : Portfolio.Row) (tail : List Raw) :=
  Active a v → Valid e a v tail

structure Service (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends BankReleaseGuard.Service s p xs len e keys addr where
  pageRoom : 1768 ≤ s.stackSp.toNat
  pages : ∀ v, Ready s p xs len e keys → BankReleaseRow.Loaded s p xs e addr v →
    Allowed (rows s p xs) v → Active (rows s p xs) v →
    ∀ page raw, Venue.Tick.pageKey e (rows s p xs).risk (Wire.read (rows s p xs).exec.data 79 2)
      (location (rows s p xs) v) = some page → RiskWire.lookup (witnesses s p xs) page = some raw →
      Window s raw
  address : ∀ ctx t u z v, Ready s p xs len e keys → Prepared s t u p xs len ctx e addr v →
    Allowed (rows s p xs) v → Active (rows s p xs) v →
    make p xs ctx (rows s p xs) u = .ok () z →
    ∃ page, Response (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240) e (rows s p xs)
      (location (rows s p xs) v) page

theorem moved (win : Window s raw) (stable : CollectSearch.Stable s t) : Window t raw :=
  ⟨win.1,fun acc im => win.2 acc (CollectTable.moved (fun j ge => (stable j ge).symm) im)⟩

variable (h : Service s p xs len e keys addr)
include h

theorem visit (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (ok : Allowed (rows s p xs) v) (live : Active (rows s p xs) v)
    (made : make p xs ctx (rows s p xs) u = .ok () z)
    (im : BankReleaseClass.Image u z ctx (rows s p xs) v) :
    ∃ page, TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240) e
        (rows s p xs).exec (rows s p xs).risk (location (rows s p xs) v)
        (witnesses s p xs) [addr.risk,addr.state] page ∧
      ∀ raw, RiskWire.lookup (witnesses s p xs) page = some raw →
        Window (saved z ctx (recAt p xs)) raw := by
  obtain ⟨page,resp⟩ := h.address ctx t u z v ready prep ok live made
  have room := h.pageRoom
  have visit := BankReleaseVisit.inputs h.toService ready prep ok live im (by omega) resp
  refine ⟨page,visit,?_⟩
  intro raw sel
  have win := h.pages v ready prep.loaded ok live page raw (TickOldCell.key visit) sel
  have level := prep.initial.frame.level
  rw [prep.initial.level] at level
  have cap := Nat.le_trans h.top (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  obtain ⟨made,data⟩ := fields im live
  have f := (generation made (by omega) (recAt p xs) data).1
  have keep := (BankReleaseLive.table f prep.step.site.view (by omega)).2.2
  exact moved win fun j ge => (keep j ge).trans (BankWithdrawalSlot.stable h.wire prep.bank j ge)

theorem decideOld (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (ok : Allowed (rows s p xs) v) (input : Member u p xs ctx (rows s p xs) v)
    (made : make p xs ctx (rows s p xs) u = .ok () z)
    (im : BankReleaseClass.Image u z ctx (rows s p xs) v)
    (inactive : ¬ Active (rows s p xs) v → old p xs ctx u = .ok () z) :
    FundSpec.Spec u (old p xs ctx) (Indexed e (rows s p xs) v (witnesses s p xs))
      (fun w => Kept u w ctx (Cost (rows s p xs) v)) := by
  unfold Indexed Cost
  by_cases live : Active (rows s p xs) v
  · obtain ⟨_,op,window⟩ := visit h ready prep ok live made im
    have room := h.pageRoom
    have l := prep.bank.level
    rw [dite_eq_left live]
    have d := BankReleasePrior.decision input ok live made op window (by split at l <;> omega)
    exact ⟨fun yes => d.complete (yes live),fun res =>
      ⟨fun _ => (d.committed res).1,(d.committed res).2⟩⟩
  · rw [dite_eq_right live]
    exact ⟨fun _ => ⟨z,inactive live⟩,fun res =>
      ⟨fun act => (live act).elim,BankReleaseAfter.inactive input live res⟩⟩

end Program.BankReleasePrevious
