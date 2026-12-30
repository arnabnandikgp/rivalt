import BankFundMeta

namespace Program.BankFundService
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace
variable (body : Body xs (receiver s p xs len))

abbrev ServiceAt (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (acc : Bool) :=
  Service t (ObserveFundRecord.args t (accPtr p xs 3) acc) (accPtr p xs 0)
    (accPtr p xs (atIndex acc)) (accPtr p xs 8) (OwnerPair.program p xs len) 2
    (ObserveFundRecord.space acc) e (row s p xs 0) (row s p xs (atIndex acc))
    (row s p xs 8) (ObserveFundRecord.seeds (row s p xs 3) acc)

structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  lookups : Lookups s p xs len e
  first : ∀ t, auth (slots p xs len) s = .ok () t → ServiceAt s t p xs len e false
  second : ∀ t u, auth (slots p xs len) s = .ok () t →
    create p xs len false t = .ok () u → ServiceAt s u p xs len e true
  risk : ∀ t v, auth (slots p xs len) s = .ok () t → Both t v (slots p xs len) →
    Derives e (row s p xs 5) (GovernRisk.seeds (row s p xs 2) (row s p xs 3))
      (GovernLookup.riskResult v (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5) (OwnerPair.program p xs len))

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  serialized : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  id : BankWire.program s p xs len = e.runtime.clearing
  room : 1336 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  calls : Calls s p xs len
  service : Body xs (receiver s p xs len) → Services s p xs len e

variable (h : Runtime s p xs len e keys)
include body h

theorem context : BankSetupTable.Context s p xs len e :=
  ⟨⟨h.serialized.wire,h.serialized.low,original body⟩,h.id,by have := h.room;omega,
   fun i hi => h.passive i hi (original body i hi),(h.service body).lookups⟩

variable (yes : auth (slots p xs len) s = .ok () t)
include yes

theorem start : Frame s t 336 :=
  (ObserveAccess.authorized (admin (context body h) (by have := body.count;omega) body.parents) 6007).frame _ yes

theorem first (op : create p xs len false t = .ok () u) : Invoked t u p xs false :=
  BankFundPlace.complete h.serialized body.count body.parents body.fund
    (fun b w => h.calls.first t w b yes) op

theorem second (op : create p xs len false t = .ok () u)
    (next : create p xs len true u = .ok () v) : Invoked u v p xs true :=
  BankFundPlace.complete h.serialized body.count body.parents body.acc
    (fun b w => h.calls.second t u w b yes op) next

omit yes in
theorem bank (acc : Bool)
    (fresh : CreateFresh.Linked u (accPtr p xs 0) (accPtr p xs (atIndex acc)) (accPtr p xs 8)
      (row s p xs 0) (row s p xs (atIndex acc)) (row s p xs 8) 0)
    (service : ServiceAt s u p xs len e acc) (reach : ∀ b w, openAt u w p xs len acc b → Invoked u w p xs acc)
    (room : 160 ≤ u.stackSp.toNat) (below : u.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (key : BytesAt u (AccountView.keyPtr (accPtr p xs 3)) (asBytes (row s p xs 3).account.key)) :
    ObserveFundRecord.Context u (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs (atIndex acc))
      (accPtr p xs 8) (OwnerPair.program p xs len) e
      (row s p xs 0) (row s p xs 3) (row s p xs (atIndex acc)) (row s p xs 8) acc := by
  have tab := (context body h).table
  have cnt := body.count
  have range := BankFundPlace.index acc
  have idx : atIndex acc < xs.length := by omega
  have place := (bound tab (i := 3) (by omega)).key
  have left := BankSetupRegion.beyond tab (j := 3) (by omega) (by decide)
  have right := BankSetupRegion.owner tab idx
  have sep := BankSetupSpace.boundary tab (i := 3) (by omega) idx (n := 0) (by decide)
  unfold GovernRoute.data at sep
  have data := (bound tab (i := 3) (by omega)).data
  have low := (bound tab (i := 3) (by omega)).base
  refine ⟨mapping (BankSetupSearch.funding room (accPtr p xs 3) acc)
    (count := 2) (by decide) fresh service,?_,BankSetupSpace.key tab (i := 3) (by omega) idx,
    BankSetupSpace.before tab (Nat.zero_le _) idx,BankSetupSpace.before tab (Nat.le_refl _) idx,
    fun w b op => (reach b w op).frame.schedule⟩
  intro w b op
  exact BankSetupMap.read (reach b w op).frame key (by omega) (by omega) (by rw [asBytes,Wire.width];omega)

end Program.BankFundService
