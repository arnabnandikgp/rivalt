import BankListingStart

namespace Program.BankListingMap
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateList (payer cfg domainPtr marketPtr statePtr system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
variable {v : SvmState} {mb sb : UInt8} {k : Nat}
open BankListingStart BankSetupLedger

theorem area (room : 160 ≤ t.stackSp.toNat) (msg : Ptr) :
    BankRegSearch.Area t (CreateListBank.args t msg) (CreateListBank.buf t) := by
  let q := CreateListBank.buf t
  have top : q.toNat+160 = t.stackSp.toNat := BankSetupSearch.level room
  have start : OwnerScratch.Below t {t with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := OwnerScratch.writeWord start 145 0x74656b72616d
    (by change q.toNat+145+8 ≤ _;omega)
  have a := OwnerScratch.writePair word 0 (q+145) 6 (by change q.toNat+0+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair a 16 (msg+8) 4
    (by change q.toNat+16+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

theorem swapped {pid : Ptr} (room : 160 ≤ t.stackSp.toNat)
    (ok : CreateSingle.search (CreateListBank.swap t v) (CreateListBank.buf t) 2 pid = .ok 0 u) :
    (∀ x : Ptr, t.stackSp.toNat ≤ x.toNat → u.mem x = v.mem x) ∧ u.rent = v.rent := by
  let q := CreateListBank.buf t
  have top : q.toNat+160 = t.stackSp.toNat := BankSetupSearch.level room
  have hi := t.stackSp.toNat_lt
  have out : (q+112).toNat = q.toNat + 112 :=
    u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  have bump : (q+144).toNat = q.toNat + 144 :=
    u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have word : (q+145).toNat = q.toNat + 145 :=
    u64_add_ofNat_toNat_noWrap (k := 145) (by omega)
  refine ⟨?_,(BankSetupSearch.schedule ok).trans (show (CreateListBank.swap t v).rent = v.rent from rfl)⟩
  intro x low
  change CreateSingle.search (CreateListBank.swap t v) q 2 pid = .ok 0 u at ok
  have keep := CollectCall.preserved ok (by omega) x (by omega) (by omega)
  rw [keep,CreateListBank.swap]
  exact MemBytes.writeU64_mem_outside v (q+145) x 0x65746174736d (by omega) (by omega)

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem link :
    GovernRoot.Linked s (payer p xs) (cfg p xs) (domainPtr p xs) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) (row s p xs 2) :=
  BankCreationAccess.authority h.bank (table h sh) (by have cnt : xs.length = 6 := sh.fits.1;omega)
    sh.parent (h.authority sh)

variable (auth : root p xs len s = .ok () t)
include auth
theorem frame : Frame s t 160 := (GovernRoot.authority (link h sh)).frame t auth

theorem fresh (idx : i < xs.length) (valid : Valid xs i 5) :
    CreateFresh.Linked t (payer p xs) (accPtr p xs i) (system p xs)
      (row s p xs 0) (row s p xs i) (row s p xs 5) 0 := by
  have cnt : xs.length = 6 := sh.fits.1
  have r := BankSetupFresh.linked h.bank.wire (frame h sh auth) (by omega)
    idx (by omega : 5 < xs.length) sh.parent.first valid.1.dst valid.1.sys
  rw [valid.2] at r
  exact r

theorem mapping :
    CreateListBank.Context t (payer p xs) (marketPtr p xs) (statePtr p xs) (system p xs)
      (OwnerPair.program p xs len) (OwnerPair.message p xs) e (row s p xs 0) (row s p xs 3)
      (row s p xs 4) (row s p xs 5) (number s p xs len) := by
  have cnt : xs.length = 6 := sh.fits.1
  have idx : 3 < xs.length := by omega
  have tab := table h sh
  have pre := fresh h sh auth (by omega) sh.state
  have a := fresh h sh auth idx sh.market
  have f := frame h sh auth
  have level := f.level
  have room : 160 ≤ t.stackSp.toNat := by have := h.room;omega
  have top : (CreateListBank.buf t).toNat + 160 = t.stackSp.toNat := BankSetupSearch.level room
  have low : t.stackSp.toNat ≤ ACC_MEM_LO.toNat := by have := tab.below;omega
  have upper := t.stackSp.toNat_lt
  have svc := h.market sh t auth
  refine ⟨⟨a,by omega,by decide,svc.derives,?_,?_,svc.bank⟩,pre,?_,
    fun v mb call => (h.one sh t v mb auth call).schedule⟩
  · intro z yes
    have addr := a.dest.address
    exact (OwnerScratch.keepInput addr.bytes addr.above
      (BankRegSearch.preserved (area room (OwnerPair.message p xs)) yes).1).data
  · intro z yes
    exact (BankRegSearch.preserved (area room (OwnerPair.message p xs)) yes).2
  · intro v mb call
    have keep := h.one sh t v mb auth call
    have input := BankCreationCarry.linked tab idx (by decide) (by decide : (83:Ptr).toNat ≤ 10240)
      low keep (by decide : 3 < 4) (by omega) (by decide : 3 < 5) (by omega) pre
    have state := h.state sh t v mb auth call
    refine ⟨input,by omega,by decide,state.derives,?_,?_,state.bank⟩
    · intro z yes
      have key := input.dest.address
      exact (BankFundMeta.keep key.bytes (by
        intro x first _
        exact (swapped room yes).1 x (Nat.le_trans pre.dest.address.above first))).data
    · intro z yes
      exact (swapped room yes).2

end Program.BankListingMap
