import FirmEnrollScope

namespace Program.FirmEnrollStart
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope
open FirmWriteRule (blank)

abbrev proto (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) (k : UInt8) :=
  blank e (row s p xs 1) (row s p xs 4) (row s p xs 5) k

abbrev targetBook (p : Ptr) (xs : List SerializedAccSpec) := data (dest p xs)

abbrev Created (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) :=
  Allocated t (payer p xs) (dest p xs) (program p xs len) 1750
    (row s p xs 1).account.key env.runtime.clearing (funds s (payer p xs)) (cost s 1750)

structure Blank (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) (k : UInt8) : Prop where
  saved : start p xs k t = .ok () u
  chunk : FundChunk.Chunk t u (targetBook p xs) 1750 (proto s p xs e k).data
  scope : Scope s u p xs
  slack : 328 < u.stackSp.toNat
  align : u.stackSp.toNat % 8 = 0
  slot : u.slot = e.slot
  time : u.unixTimestamp = e.time

variable (opened : allocating s t p xs len bump)
include h many tag opened

theorem allocated : Created s t p xs len env := by
  have zero := ((CreateFresh.fresh (linked h many)).mp opened.1).1.2.2.2.1
  exact (CreateSingle.allocation (mapping h many tag zero) opened).2

theorem prepared :
    ∃ u, Blank s t u p xs len (rt s env addr).env bump := by
  obtain ⟨call,room,align,slot,time⟩ := h.call many tag t bump opened
  have tab := table h
  have scope : Scope s t p xs := ⟨call.stack,call.keep⟩
  have alloc := allocated h many tag opened
  have ref := (retained tab many (i := 4) (by omega) (by decide) (by decide) scope).1
  obtain ⟨u,save,write⟩ := FirmEnrollBlank.initialized (o := payer p xs) (c := dest p xs)
    (b := lane p xs) (owner := row s p xs 1) (cap := row s p xs 4)
    alloc.zero alloc.signer ref.info.address
    (BankSetupSpace.key tab (by decide) (by omega)) (BankSetupSpace.key tab (by decide) (by omega))
    (rt s env addr).env (row s p xs 5) bump
  have tr := write.write.quiet
  simp only [traceOf,Prod.mk.injEq] at tr
  refine ⟨u,save,write,⟨by rw [write.level];exact call.stack,?_⟩,
    by rw [write.level];exact room,by rw [write.level];exact align,tr.2.1.trans slot,tr.1.trans time⟩
  intro j hi away
  exact (write.frame j (apart tab many j away)).trans (call.keep j hi away)

end Program.FirmEnrollStart
