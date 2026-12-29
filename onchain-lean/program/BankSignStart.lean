import BankCreationAccess

namespace Program.BankSignStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open CreateSign (payer cfg domainPtr dst system)
open BankCreationAccess

abbrev chain (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  FundReportInput.key32 (args s p xs len) 8

abbrev opened (t w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened t (CreateSign.args t (domainPtr p xs)) w (payer p xs) (dst p xs) (system p xs)
    (OwnerPair.program p xs len) (CreateSign.buf t) 2 76 b

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  fits : Fits xs len .signing
  parent : BankParents.Parents xs pid
  fresh : Valid xs 3 4

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .signing
  room : 584 ≤ s.stackSp.toNat
  authority : Shape xs (receiver s p xs len) len → Parents s p xs len e
  service : Shape xs (receiver s p xs len) len → ∀ t, root p xs len s = .ok () t →
    BankRegSearch.Service t (CreateSign.args t (domainPtr p xs))
      (payer p xs) (dst p xs) (system p xs) (OwnerPair.program p xs len)
      (CreateSign.buf t) 2 76 e (row s p xs 0) (row s p xs 3) (row s p xs 4)
      (CreateSign.seeds (row s p xs 2))
  frame : Shape xs (receiver s p xs len) len → ∀ t b w, root p xs len s = .ok () t →
    opened t w p xs len b → Call t w (payer p xs) (dst p xs) 76

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 5 := sh.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl
  · exact sh.parent.first
  · exact sh.parent.config.original
  · exact sh.parent.domain.original
  · exact sh.fresh.1.dst
  · exact sh.fresh.1.sys

theorem area (room : 160 ≤ s.stackSp.toNat) (d : Ptr) :
    BankRegSearch.Area s (CreateSign.args s d) (CreateSign.buf s) := by
  let q := CreateSign.buf s
  have top : q.toNat + 160 ≤ s.stackSp.toNat := by
    unfold q CreateSign.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := RegisterLookup.writeFour start 145 0x6e676973 (by change q.toNat+145+4 ≤ _;omega)
  have first := OwnerScratch.writePair word 0 (q+145) 4 (by change q.toNat+0+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair first 16 (AccountView.keyPtr d) 32
    (by change q.toNat+16+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

variable (h : Context s p xs len e keys)
include h

theorem required (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 5 := fits.1
  rw [route h.bank.wire h.bank.selector fits] at ok
  simp only [body,CreateSign.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,auth,_,paid,_⟩ := ok
  obtain ⟨parents,f⟩ := BankParents.authority h.bank.wire (by omega) auth
  obtain ⟨a,d,y,zero,_⟩ := BankSetupFresh.required h.bank.wire f (by omega)
    (by omega : 3 < xs.length) (by omega : 4 < xs.length) paid
  exact ⟨fits,parents,⟨⟨a,d,y⟩,zero⟩⟩

end Program.BankSignStart
