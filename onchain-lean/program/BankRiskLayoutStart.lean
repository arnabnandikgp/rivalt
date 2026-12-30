import BankCreationParent

namespace Program.BankRiskLayoutStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateLayout (payer cfg marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

abbrev tick (bs : Bytes) := u64 bs 8
abbrev shards (bs : Bytes) := u16 bs 16
abbrev cap (bs : Bytes) := u64 bs 18

abbrev root (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Create.protocolRecord (payer p xs) (cfg p xs) (OwnerPair.program p xs len)
abbrev listed (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Create.marketRecord (marketPtr p xs) (OwnerPair.program p xs len)
def Auth (s u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  ∃ t, root p xs len s = .ok () t ∧ listed p xs len t = .ok () u
abbrev opened (s u w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened s (CreateLayout.args u (marketPtr p xs)) w (payer p xs) (dst p xs)
    (system p xs) (OwnerPair.program p xs len) (CreateLayout.buf u) 2 64 b

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  fits : Fits xs len .layout
  fresh : Valid xs 3 4
  config : Field xs 1 42 pid
  market : Field xs 2 83 pid

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .layout
  room : 584 ≤ s.stackSp.toNat
  config : Shape xs (receiver s p xs len) len → GovernCheck.Derives e (row s p xs 1)
    [Creation.seed "cfg"] (GovernLookup.protocolResult s (cfg p xs) (OwnerPair.program p xs len))
  market : Shape xs (receiver s p xs len) len → ∀ t, root p xs len s = .ok () t →
    GovernCheck.Derives e (row s p xs 2) [Creation.seed "market",field (row s p xs 2) 42 4]
      (GovernLookup.marketResult t (marketPtr p xs) (OwnerPair.program p xs len))
  service : Shape xs (receiver s p xs len) len → ∀ u, Auth s u p xs len →
    BankRegSearch.Service s (CreateLayout.args u (marketPtr p xs))
      (payer p xs) (dst p xs) (system p xs) (OwnerPair.program p xs len)
      (CreateLayout.buf u) 2 64 e (row s p xs 0) (row s p xs 3) (row s p xs 4)
      (CreateLayout.seeds (row s p xs 2))
  frame : Shape xs (receiver s p xs len) len → ∀ u b w, Auth s u p xs len →
    opened s u w p xs len b → Call u w (payer p xs) (dst p xs) 64

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 5 := sh.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl
  · exact sh.fresh.1.payer
  · exact sh.config.original
  · exact sh.market.original
  · exact sh.fresh.1.dst
  · exact sh.fresh.1.sys

theorem area (room : 160 ≤ s.stackSp.toNat) (m : Ptr) :
    BankRegSearch.Area s (CreateLayout.args s m) (CreateLayout.buf s) := by
  let q := CreateLayout.buf s
  have top : q.toNat + 160 ≤ s.stackSp.toNat := by
    unfold q CreateLayout.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := OwnerScratch.writeWord start 145 0x79616c5f6b736972
    (by change q.toNat+145+8 ≤ _;omega)
  have last := RegisterLookup.writeFour word 153 0x74756f (by change q.toNat+153+4 ≤ _;omega)
  have first := OwnerScratch.writePair last 0 (q+145) 11 (by change q.toNat+0+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair first 16 (AccountView.dataPtr m+42) 4
    (by change q.toNat+16+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

theorem required (h : Context s p xs len e keys) (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 5 := fits.1
  rw [route h.bank.wire h.bank.selector fits] at ok
  simp only [body,CreateLayout.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,fresh,t,first,u,second,_⟩ := ok
  obtain ⟨a,d,y,zero,_,same⟩ := BankSetupFresh.required h.bank.wire (initial s) (by omega)
    (by omega : 3 < xs.length) (by omega : 4 < xs.length) fresh
  subst v
  have room := h.room
  obtain ⟨cfg,f,_⟩ := BankCreationParent.protocol (by omega) first
  have mk := BankFundReads.market (by have := f.level;omega) second
  exact ⟨fits,⟨⟨a,d,y⟩,zero⟩,BankDescriptor.passed h.bank.wire (by omega) (initial s) cfg,
    BankDescriptor.passed h.bank.wire (by omega) f mk.1⟩

end Program.BankRiskLayoutStart
