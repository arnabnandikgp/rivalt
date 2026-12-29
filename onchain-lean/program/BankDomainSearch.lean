import BankDomainArea

namespace Program.BankDomainSearch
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

open BankDomainArea OwnerScratch

theorem success {d r count : Ptr} (ok : Create.find d pid r count s = .ok b t) :
    ∃ u, CreateFind.lookup s r count pid = .ok 0 u ∧ t = CreateFind.finish u r count := by
  simp only [Create.find,bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,
    beq_iff_eq,requireKeyEq_ok_iff] at ok
  obtain ⟨_,⟨_,rfl⟩,rc,_,call,_,⟨eq,rfl⟩,_,⟨_,rfl⟩,rest⟩ := ok
  subst rc
  refine ⟨_,call,?_⟩
  simp only [Owner.seed,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,loadU8,rawLoadU8,
    SvmStep.ok.injEq] at rest
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩ := rest
  rfl

theorem read (room : 160 ≤ s.stackSp.toNat) (ok : CreateDomainFlow.authority x s = .ok ab t) :
    s.mem x.auth = ABI.nonDupMarker ∧ Frame s t 160 ∧ t.rent = s.rent := by
  rw [CreateDomainFlow.authority,Create.vaultAuthority,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨a,check,rest⟩ := ok
  obtain ⟨marker,eq⟩ := (requireNonDup_ok_iff ..).mp check
  subst a
  have found : Create.find x.auth x.pid (buf s) 3 (authArgs s x.msg) = .ok ab t := by
    simp only [Bind.bind,SolanaM.bind,Owner.seed,storeU64,storeU16,rawStoreU64,rawStoreU16,
      authArgs,OwnerScratch.pair] at rest ⊢
    exact rest
  obtain ⟨u,yes,rfl⟩ := success found
  obtain ⟨f,rent⟩ := BankRegSearch.preserved (authArea room x.msg) yes
  have top : (buf s).toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have a := writePair f (3*16) (buf s+144) 1 (by change (buf s).toNat+48+16 ≤ _;omega)
  have last := writePair a 96 (buf s) (3+1) (by change (buf s).toNat+96+16 ≤ _;omega)
  refine ⟨marker,⟨?_,last.keep,?_⟩,?_⟩
  · unfold CreateFind.finish
    rw [last.sp]
    exact top
  · have trace := BankActiveQuiet.search (buf s) 3 x.pid (buf s+112) (buf s+144) (authArgs s x.msg)
    change observed (CreateFind.lookup (authArgs s x.msg) (buf s) 3 x.pid) = _ at trace
    rw [yes] at trace
    exact trace
  · exact rent

theorem mapped {a : Raw} {d count : Ptr} {seeds : List Bytes}
    (room : 160 ≤ s.stackSp.toNat) (sc : BankRegSearch.Area s t (buf s))
    (small : count ≤ 5) (key : Address.Stored s (AccountView.keyPtr d) a.account.key)
    (lookup : e.derive seeds = CreateFind.result (buf s) (CreateFind.lookup t (buf s) count pid)) :
    CreateDomainLookup.Lookup t d pid (buf s) count e a seeds := by
  have top : (buf s).toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  refine ⟨by rw [top];exact Nat.le_of_lt s.stackSp.toNat_lt,small,lookup,?_⟩
  intro u yes
  exact (keepInput key.bytes key.above (BankRegSearch.preserved sc yes).1).data

end Program.BankDomainSearch
