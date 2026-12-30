import BankReleaseWindow

namespace Program.BankReleaseSite
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

open BankReleaseBoot
variable {q : Ptr} {ip : Raw} {addr : RiskWire.Keys}

open BankReleaseWindow
variable {c : CashAccounts.Context} {tail : List Raw} {v : Portfolio.Row}

abbrev pp (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 3)

abbrev book (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  view s (pp p xs) (rows s p xs).pos

variable (svc : Services s p xs len e keys) (ready : Ready s p xs len e keys)
include svc ready

theorem window :
    ACC_MEM_LO.toNat ≤ (origin (pp p xs)).toNat ∧ (origin (pp p xs)).toNat+1698 ≤ 2^64 :=
  bounds ⟨svc.wire.wire,svc.wire.low,(BankAlias.distinct svc.canonical).mpr ready.2.2.1⟩ ready.1.1

theorem projection :
    RiskWire.marketAt (book s p xs) 0 = UInt32.ofNat (Wire.read (rows s p xs).pos.data 53 4) ∧
    RiskWire.readLeg (book s p xs) 0 = Venue.Release.leg (rows s p xs).pos := by
  have sh := ready.2.2.2.1
  have info := images svc.wire svc.id ready.1.1 sh (svc.passive sh)
  exact BankReleaseWindow.projection info.pos.bytes info.ps (window svc ready).2

theorem site (start : Started s t p xs len ctx e)
    (domain : c.domain.key = (rows s p xs).domain.account.key) :
    CollectSite.Site t ctx (origin (pp p xs)) e c (book s p xs) (witnesses s p xs) [] := by
  have sh := ready.2.2.2.1
  have lo := ready.1.1
  have f := start.frame
  have high : Frame (CollectTable.input s) (CollectTable.input t) 0 :=
    ⟨rfl,fun j ge => f.keep _ (Nat.le_trans svc.wire.low ge),f.trace⟩
  have pid := (BankLayout.instruction (BankWithdrawalSlot.input svc.wire) (Nat.le_refl _)).2.2
  change Address.Stored _ _ (BankWire.program s p xs len) at pid
  rw [svc.id] at pid
  have d := BankWithdrawalSlot.image svc.wire (i := 1) (by omega) sh.domain.original
    (svc.passive sh 1 (by decide) (by decide))
  obtain ⟨lower,upper⟩ := window svc ready
  obtain ⟨win,size⟩ := capture (s := s) upper (rows s p xs).pos
  refine ⟨start.view,?_,?_,start.time,
    OwnerScratch.keepInput win (Nat.le_trans svc.wire.low lower) (below f),size,lower⟩
  · rw [start.pointers.program];exact keyAfter pid high
  · rw [start.pointers.domain,domain];exact keyAfter d.info.address high

omit svc ready in
theorem space (start : Started s t p xs len ctx e)
    (big : 1336 ≤ s.stackSp.toNat) (top : s.stackSp.toNat ≤ STACK_MEM_HI.toNat) :
    CollectSite.RowSpace t ctx (ctx+160) CollectPortfolio.zero := by
  have n := start.frame.level
  rw [start.level] at n
  have low := Nat.le_trans top (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  have addr : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  exact ⟨by rw [start.level];omega,by omega,by omega,start.empty.sums⟩

end Program.BankReleaseSite
