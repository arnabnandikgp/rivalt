import LaneControlReady

namespace Program.LaneControlAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}

open LaneControlFront (Front start image)
open LaneControlSigner (make search)
open BankSetupSearch (base)
open LaneControlDecision (Caller)
open LaneControlReady (Last)
variable {seeds : Ptr}

def request (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  Caller e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (row s p xs 4) (row s p xs 5) (row s p xs 6) (message s p xs len)

def Links (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  FirmWriteRule.registered e.clearing.env (row s p xs 0) (row s p xs 1) (row s p xs 2) = true ∧
  key (row s p xs 1) 110 = (row s p xs 4).account.key ∧
  key (row s p xs 1) 142 = (row s p xs 5).account.key ∧
  key (row s p xs 2) 78 = (row s p xs 6).account.key

def Controller (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  (e.clearing.find (LaneControlRule.seeds (row s p xs 2))).map Prod.fst = some (row s p xs 3).account.key

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) : Prop where
  table : BankTable.Table s p xs len
  count : xs.length = 7
  tag : Select s p len xs
  distinct : ((BankTable.records s p xs).map (·.account.key)).Nodup
  pid : BankWire.program s p xs len = e.clearing.env.clearing
  room : 1200 ≤ s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  auth : Front s p xs e →
    FirmPermit.Service s (owner p xs) (reg p xs) (lane p xs) (program p xs len)
      (row s p xs 1) (row s p xs 2) e.clearing.env
  find : Front s p xs e → ∀ t, identify p len xs s = .ok () t →
    search t (lane p xs) (program p xs len) = e.clearing.find (LaneControlRule.seeds (row s p xs 2))

theorem slots (s : SvmState) (p : Ptr) (n : xs.length = 7) :
    BankTable.records s p xs = LaneControlRule.roles
      (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (row s p xs 4) (row s p xs 5) (row s p xs 6) := by
  rw [BankTable.records,n];rfl

variable (h : Context s p len xs e)
include h

theorem split : request s p len xs e ↔
    Front s p xs e ∧ Links s p xs e ∧ Controller s p xs e ∧ Last s p len xs := by
  have distinct := h.distinct
  rw [slots _ _ h.count] at distinct
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  simp only [request,Caller,Front,Links,Controller,Last,size,distinct,h.tag.2]
  grind

theorem auth (first : Front s p xs e) :
    Spec s (identify p len xs s) 216 (Links s p xs e) := by
  have im := image h.table h.count
  exact LaneControlPermit.spec (owner:=row s p xs 0) (im 0 (by decide)).info.address
    (im 1 (by decide)) (im 2 (by decide)) (im 4 (by decide)) (im 5 (by decide))
    (im 6 (by decide)) first.2.2.2 (by have := h.room;omega) (h.auth first)

theorem controller (first : Front s p xs e) (id : identify p len xs s = .ok () t) :
    (∃ k u, signer p len xs t = .ok k u) ↔ Controller s p xs e := by
  have fr := (auth h first).frame _ id
  have high : 160 ≤ t.stackSp.toNat := by have := fr.level;have := h.room;omega
  have key := keyAfter (image h.table h.count 3 (by decide)).info.address fr
  rw [Controller,←h.find first t id]
  constructor
  · rintro ⟨k,u,hit⟩
    exact ((LaneControlSigner.result high key).mp hit).2.1
  intro yes
  have call : ∃ w, LaneControlSigner.step t (lane p xs) (program p xs len) = .ok 0 w := by
    unfold search CreateFind.result at yes
    split at yes
    · contradiction
    · split at yes
      · next z => rw [← z];exact ⟨_,by assumption⟩
      · contradiction
  obtain ⟨w,call⟩ := call
  exact ⟨base t,CreateFind.finish w (base t) 2,(LaneControlSigner.result high key).mpr
    ⟨rfl,yes,w,call,rfl⟩⟩

theorem signerFrame (first : Front s p xs e) (id : identify p len xs s = .ok () t)
    (ok : signer p len xs t = .ok seeds u) : seeds = base t ∧ Frame s u 376 := by
  have fr := (auth h first).frame _ id
  have high : 160 ≤ t.stackSp.toNat := by have := fr.level;have := h.room;omega
  have key := keyAfter (image h.table h.count 3 (by decide)).info.address fr
  exact ⟨(LaneControlSigner.unpack.mp ok).1,compose fr (LaneControlSigner.frame high key ok)⟩

end Program.LaneControlAccess
