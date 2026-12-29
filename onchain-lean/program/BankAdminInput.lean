import BankServices

namespace Program.BankAdminInput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount
open BankOriginal BankAuthority
open GovernCheck Governance
open BankServices

variable (runtime : RuntimeInput s p xs len e)
include runtime

theorem data (idx : i < xs.length) (slot : Field xs i n (receiver s p xs len)) :
    Data xs i n := ⟨idx,slot.width,runtime.data i idx slot.original slot.owner⟩

variable (shape : Body xs (receiver s p xs len))
include shape

theorem core : BankAuthority.Core s p xs len e := by
  have many : 3 ≤ xs.length := by
    rcases shape.2 with ⟨count,_⟩|⟨_,count|⟨count,_⟩⟩ <;> omega
  have calls := runtime.service shape
  exact ⟨table runtime.serialized shape,runtime.id,by have := runtime.room;omega,
    data runtime (by omega) shape.1.config,data runtime (by omega) shape.1.domain,
    calls.protocol,calls.domain⟩

theorem market (many : 5 ≤ xs.length) : BankGate.Market s p xs len e := by
  have calls := runtime.service shape
  rcases shape.2 with ⟨count,_⟩|⟨pair,_⟩
  · omega
  exact ⟨core runtime shape,data runtime (by omega) pair.market,data runtime (by omega) pair.state,
    runtime.serialized.room,calls.market many,calls.state many⟩

theorem input : BankAdminResult.Input s p xs len e := by
  refine ⟨runtime.serialized.wire,runtime.serialized.low,?_,?_,?_⟩
  · intro count wide tag
    rcases shape.2 with ⟨_,role⟩|⟨_,n|⟨n,_⟩⟩
    · exact ⟨core runtime shape,wide,count,tag,data runtime (by omega) role,
        (runtime.service shape).role count wide,by have := runtime.room;omega,runtime.aligned,runtime.now⟩
    · omega
    · omega
  · intro count
    exact market runtime shape (by omega)
  · intro count wide tag
    rcases shape.2 with ⟨n,_⟩|⟨_,n|⟨_,snap⟩⟩
    · omega
    · omega
    exact ⟨market runtime shape (by omega),wide,count,tag,data runtime (by omega) snap,
      (runtime.service shape).risk count wide,runtime.room,runtime.aligned,runtime.slot⟩

end Program.BankAdminInput
