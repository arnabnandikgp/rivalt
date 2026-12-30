import ProducerProjected

namespace Program.ProducerShared
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerOriginal (Early)
open ProducerLedger (slots balances result)
open ProducerProjection (prediction remainder)
open ProducerComplete (settled)
open BankOriginal (Unique)
variable {accounts : List Raw} {cash : List Nat}
open ProducerKeys (Context)
variable (ctx : Context s p len xs env addr keys)
    (images : LaneEndProjected.Matches s p xs keys accounts)
    (funded : xs.length = 9 → cash = balances s p xs)

include ctx

theorem signer (many : 9 ≤ xs.length) (tag : Select s p len xs) (same : keys 0 = keys 1) :
    ProducerEnroll.entry p s = .err 2040 s := by
  have head : (descriptor xs 0).isDup = false := by
    cases eq : (descriptor xs 0).isDup
    · rfl
    obtain ⟨j,hj,_⟩ := (ctx.canonical.repeated 0 (by omega)).mp eq
    omega
  have dup := (ctx.canonical.repeated 1 (by omega)).mpr ⟨0,by decide,same⟩
  have ok : requireNonDup (gov p xs) 2040 s = .ok () s :=
    (requireNonDup_ok_iff ..).mpr ⟨(BankSlot.setup ctx.wire.wire ctx.wire.low
      (BankTable.member (i := 0) (by omega)) head).1.info.marker,rfl⟩
  have no : s.mem (payer p xs) ≠ ABI.nonDupMarker := by
    intro orig
    have yes := BankShape.original (BankDescriptor.valid ctx.wire (i := 1) (by omega)) orig
    rw [dup] at yes
    contradiction
  have denied : requireNonDup (payer p xs) 2040 s = .err 2040 s := by
    simp only [requireNonDup,AccountView.requireNonDup,Bind.bind,SolanaM.bind,rawLoadU8,SvmState.readU8,
      beq_eq_false_iff_ne.mpr no]
    rfl
  have first : ProducerEnroll.originals (gov p xs) (payer p xs) (cfg p xs) (dom p xs)
      (margin p xs) (reg p xs) (system p xs) s = .err 2040 s := by
    rw [ProducerEnroll.originals,MakerClock.bind ok]
    simp only [Bind.bind,SolanaM.bind,denied]
  rw [dispatch ctx.wire.wire ctx.wire.low many tag]
  simp only [ProducerRoute.run,gate,Bind.bind,SolanaM.bind,first]

include images

omit ctx in
theorem noCalls (nine : xs.length = 9) (same : keys 0 = keys 1) :
    ProducerAliases.calls (runtime s env addr) (message s p xs len) accounts cash = [] := by
  have head := images.names
  rw [nine,show List.range 9 = [0,1,2,3,4,5,6,7,8] by decide] at head
  simp [ProducerAliases.calls,ProducerAliases.early,head,same]

theorem allOriginal (nine : xs.length = 9) (uniq : Unique xs) :
    ProducerAliases.calls (runtime s env addr) (message s p xs len) accounts cash =
      ProducerRegistration.attempts (runtime s env addr) (message s p xs len) accounts cash := by
  have yes := (ProducerKeys.names ctx images).mpr uniq
  have count : (accounts.map (·.account.key)).length = 9 := by rw [images.names,List.length_map,List.length_range,nine]
  have ok : ProducerAliases.early accounts = true := by
    unfold ProducerAliases.early
    simp only [Bool.and_eq_true,decide_eq_true_eq]
    refine ⟨yes.take,?_⟩
    rw [List.getElem?_eq_getElem (by omega)]
    simp
    intro mem
    obtain ⟨i,hi,eq⟩ := List.getElem_of_mem mem
    rw [List.length_take,count] at hi
    rw [List.getElem_take] at eq
    rw [List.Nodup,List.pairwise_iff_getElem] at yes
    apply yes i 8 (by omega) (by omega) (by omega)
    simpa only [List.getElem_map] using eq
  rw [ProducerAliases.calls,ite_eq_left ok]

end Program.ProducerShared
