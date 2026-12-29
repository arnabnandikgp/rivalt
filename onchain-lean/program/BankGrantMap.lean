import BankGrantStart

namespace Program.BankGrantMap
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateGrant (payer cfg domainPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

open BankGrantStart

theorem area (room : 160 ≤ u.stackSp.toNat) (p : Ptr) (xs : List SerializedAccSpec) :
    BankRegSearch.Area u (scratch u p xs) (CreateGrant.buf u) := by
  let q := CreateGrant.buf u
  have top : q.toNat + 160 ≤ u.stackSp.toNat := by
    unfold q CreateGrant.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below u {u with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := RegisterLookup.writeFour start 145 0x656c6f72 (by change q.toNat+145+4 ≤ _;omega)
  have a := OwnerScratch.writePair word 0 (q+145) 4 (by change q.toNat+0+16 ≤ _;omega)
  have d := OwnerScratch.writePair a 16 (AccountView.dataPtr (domainPtr p xs)+10) 2
    (by change q.toNat+16+16 ≤ _;omega)
  have m := OwnerScratch.writePair d 32 (AccountView.dataPtr (marketPtr p xs)+42) 4
    (by change q.toNat+32+16 ≤ _;omega)
  have r := OwnerScratch.writePair m 48 (OwnerPair.message p xs+8) 1
    (by change q.toNat+48+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair r 64 (OwnerPair.message p xs+9) 32
    (by change q.toNat+64+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem link :
    GovernRoot.Linked s (payer p xs) (cfg p xs) (domainPtr p xs) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) (row s p xs 2) :=
  BankCreationAccess.authority h.bank (table h sh) (by have cnt : xs.length = 6 := sh.fits.1;omega)
    sh.parent (h.authority sh)

theorem first (ok : root p xs len s = .ok () t) : Frame s t 160 :=
  (GovernRoot.authority (link h sh)).frame t ok

theorem pre (ok : root p xs len s = .ok () t) :
    CreateFresh.Linked t (payer p xs) (dst p xs) (system p xs)
      (row s p xs 0) (row s p xs 4) (row s p xs 5) 0 := by
  have cnt : xs.length = 6 := sh.fits.1
  have a := sh.fresh.1
  have r := BankSetupFresh.linked h.bank.wire (first h sh ok) (by omega)
    (by omega : 4 < xs.length) (by omega : 5 < xs.length) a.payer a.dst a.sys
  rw [sh.fresh.2] at r
  exact r

theorem market (ok : root p xs len s = .ok () t) :
    CreateLayoutGuard.Market t (marketPtr p xs) (OwnerPair.program p xs len) e (row s p xs 3) := by
  have cnt : xs.length = 6 := sh.fits.1
  have f := first h sh ok
  exact BankCreationParent.listed h.bank (table h sh) (by omega) sh.market f
    (by have := f.level;have := h.room;omega) (h.market sh t ok)

theorem same (ok : root p xs len s = .ok () t) :
    funds t (payer p xs) = funds s (payer p xs) ∧ cost t 88 = cost s 88 := by
  have cnt : xs.length = 6 := sh.fits.1
  have idx : 0 < xs.length := by omega
  refine ⟨(preserved h.bank.wire idx sh.parent.first (first h sh ok)).trans
    (preserved h.bank.wire idx sh.parent.first (initial s)).symm,?_⟩
  unfold cost
  rw [BankSetupRent.authority ok]

variable (auth : Auth s t u p xs len)
include auth

theorem second : Frame t u 88 ∧ u.rent = t.rent :=
  (checked (by have := (first h sh auth.1).level;have := h.room;omega) auth.2).2

theorem frame : Frame s u 248 := compose (first h sh auth.1) (second h sh auth).1

theorem mapping :
    CreateSingle.Mapping t (scratch u p xs) (payer p xs) (dst p xs)
      (system p xs) (OwnerPair.program p xs len) (CreateGrant.buf u) 5 88 e
      (row s p xs 0) (row s p xs 4) (row s p xs 5) (seeds s p xs len) := by
  obtain ⟨f,rent⟩ := second h sh auth
  have room := h.room
  have level := (frame h sh auth).level
  have input := pre h sh auth.1
  have svc := h.service sh t u auth
  have sc := area (u := u) (by omega) p xs
  have edge := sc.limit
  have low := h.bank.wire.low
  have high : ACC_MEM_LO.toNat + 8 ≤ 2^64 := by decide
  refine ⟨input,by omega,by decide,svc.derives,?_,?_,svc.bank⟩
  · intro z yes
    have addr := keyAfter input.dest.address f
    exact (OwnerScratch.keepInput addr.bytes addr.above (BankRegSearch.preserved sc yes).1).data
  · intro z yes
    exact (BankRegSearch.preserved sc yes).2.trans rent

end Program.BankGrantMap
