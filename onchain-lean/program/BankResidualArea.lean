import BankExecPositionSigned
import CashVaultBuffer

namespace Program.BankResidualArea
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}
open RegisterResidualRoute (domainPtr margin dst payer)
abbrev pidAt (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) := OwnerPair.program p xs len
abbrev beginAt (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  RegisterResidualRoute.before (domainPtr p xs) (margin p xs) (pidAt p xs len)

open OwnerScratch

theorem limit (room : 168 ≤ t.stackSp.toNat) :
    (RegisterResidualRoute.buf t).toNat+168 = t.stackSp.toNat := by
  unfold RegisterResidualRoute.buf
  rw [u64_sub_toNat_noWrap (by exact room),show (168:Ptr).toNat = 168 by rfl]
  omega

theorem area (room : 168 ≤ t.stackSp.toNat) (dom ma : Ptr) :
    BankRegSearch.Area t (RegisterResidualRoute.args t dom ma) (RegisterResidualRoute.buf t) := by
  let b := RegisterResidualRoute.buf t
  have top : b.toNat+168 = t.stackSp.toNat := limit room
  have start : Below t {t with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have one := writeWord start 145 0x725f726564617274 (by change b.toNat+145+8 ≤ _;omega)
  have two := writeWord one 153 0x6c617564697365 (by change b.toNat+153+8 ≤ _;omega)
  have half := CashVaultBuffer.writeHalf two 162 0 (by change b.toNat+162+2 ≤ _;omega)
  have first := writePair half 0 (b+145) 15 (by change b.toNat+0+16 ≤ _;omega)
  have id := writePair first 16 (AccountView.keyPtr dom) 32 (by change b.toNat+16+16 ≤ _;omega)
  have key := writePair id 32 (AccountView.dataPtr ma+42) 32 (by change b.toNat+32+16 ≤ _;omega)
  exact ⟨writePair key 48 (b+162) 2 (by change b.toNat+48+16 ≤ _;omega),
    by change b.toNat+152 ≤ _;omega,rfl⟩

theorem before (ok : beginAt p xs len s = .ok () t) :
    Checked s (domainPtr p xs) (pidAt p xs len) 82 ∧ t.rent = s.rent := by
  simp only [beginAt,RegisterResidualRoute.before,Owner.check,AccountView.dataLen,
    bind_ok_iff,OwnerContext.one,rawLoadU64,SvmStep.ok.injEq,require_ok_iff] at ok
  obtain ⟨v,domain,_,_,⟨rfl,rfl⟩,_,eq⟩ := ok
  subst t
  change (Govern.record (domainPtr p xs) (pidAt p xs len) 82 0x1b7329923fe7bfa7 >>= fun _ =>
    GovernLookup.domainKey (domainPtr p xs) (pidAt p xs len)) s = .ok () v at domain
  rw [bind_ok_iff,OwnerContext.one] at domain
  obtain ⟨u,head,yes⟩ := domain
  obtain ⟨check,eu⟩ := BankObserved.header head
  subst u
  exact ⟨check,BankSetupRent.checkedKey (s := GovernLookup.domainArgs s (domainPtr p xs))
    (q := domainPtr p xs) (t := v) (pid := pidAt p xs len)
    (b := s.stackSp-88) (n := 3) (off := 56) yes⟩

end Program.BankResidualArea
