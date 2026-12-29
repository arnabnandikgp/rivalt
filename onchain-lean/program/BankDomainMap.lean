import BankDomainRequired

namespace Program.BankDomainMap
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}
open BankDomainStage
open BankDomainStart

open BankDomainArea
theorem mapped {g d sys count space : Ptr} {o a y : Raw} {seeds : List Bytes}
    (room : 160 ≤ s.stackSp.toNat) (sc : BankRegSearch.Area s t (buf s))
    (small : count ≤ 5) (fresh : CreateFresh.Linked s g d sys o a y 0)
    (svc : BankRegSearch.Service s t g d sys pid (buf s) count space e o a y seeds) :
    CreateSingle.Mapping s t g d sys pid (buf s) count space e o a y seeds := by
  have top : (buf s).toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  refine ⟨fresh,by rw [top];exact Nat.le_of_lt s.stackSp.toNat_lt,small,svc.derives,?_,?_,svc.bank⟩
  · intro z yes
    have addr := fresh.dest.address
    exact (OwnerScratch.keepInput addr.bytes addr.above (BankRegSearch.preserved sc yes).1).data
  · intro z yes
    exact (BankRegSearch.preserved sc yes).2

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem link :
    CreateLayoutGuard.Protocol s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) := by
  have cnt : xs.length = 9 := sh.fits.1
  have tab := table h sh
  have pid := (BankLayout.instruction tab.wire tab.below).2.2
  rw [h.bank.id] at pid
  have a := BankCreationParent.data h.bank (by omega) sh.config
  exact ⟨BankTable.image tab a,(slot tab (i := 0) (by omega)).info.address,pid,
    BankTable.size.trans a.width,Nat.le_trans (by decide) h.room,(h.service sh).cfg⟩

variable (auth : root (layout p xs len) s = .ok () t)
include auth

theorem frame : Frame s t 72 := (CreateLayoutGuard.protocol (link h sh)).frame t auth

theorem start : Stage s t p xs 3 := by
  have cnt : xs.length = 9 := sh.fits.1
  exact step h.bank.wire (base h.bank.wire cnt sh.domain.1.payer) (by omega) (frame h sh auth)

variable (first : dom (layout p xs len) t = .ok db u)
include first

theorem allocated : Stage s u p xs 4 ∧ 320 ≤ u.stackSp.toNat ∧ u.rent = t.rent := by
  have cnt : xs.length = 9 := sh.fits.1
  obtain ⟨one,room⟩ := h.calls.one t u db auth first
  exact ⟨next h.bank.wire (start h sh auth) (by omega : 3 < xs.length) (by decide) (by decide)
    sh.domain.1.payer sh.domain.1.dst one (by decide : (82:Ptr).toNat ≤ 10240),room,one.schedule⟩

variable (sign : CreateDomainFlow.authority (layout p xs len) u = .ok ab v)
include sign

theorem checked :
    Stage s v p xs 4 ∧ 160 ≤ v.stackSp.toNat ∧ v.rent = t.rent ∧
      funds v (accPtr p xs 0) = funds u (accPtr p xs 0) := by
  have cnt : xs.length = 9 := sh.fits.1
  obtain ⟨st,room,rent⟩ := allocated h sh auth first
  obtain ⟨_,f,same⟩ := BankDomainSearch.read (by omega) sign
  have a := BankFundSpace.slot h.bank.wire (by omega) sh.domain.1.payer
  have off := a.funds
  have pad := a.pad
  have cap := (accPtr p xs (0+1)).toNat_lt
  have down := st.level
  have low := BankDomainStage.low h.bank.wire (by omega : 0 < xs.length)
  exact ⟨step h.bank.wire st (by omega) f,by have := f.level;omega,same.trans rent,
    CreateGrantClock.balance (below f) (by omega) (by omega)⟩

end Program.BankDomainMap
