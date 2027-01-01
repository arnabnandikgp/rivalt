import LaneEndAliasSeek

namespace Program.LaneEndUnique
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open LaneEndCursor
variable {id : Key} (keyAt : AccountImage.KeyAt t q id)

open LaneEndAliasSeek (Hit)
variable {a d l : Ptr} {owner domain cash : Key}

def Fixed (xs : List SerializedAccSpec) := ∀ i, i < 6 → (descriptor xs i).isDup = false

theorem none (front : Fixed xs) (size : xs.length = 6) : BankOriginal.Unique xs :=
  fun i hi => front i (by omega)

theorem one (front : Fixed xs) (size : xs.length = 7)
    (hit : Hit xs 5 s p a owner) : BankOriginal.Unique xs := by
  obtain ⟨j,lo,hi,fresh,_⟩ := hit
  intro i member
  by_cases before : i < 6
  · exact front i before
  rw [show i = j by omega]
  exact fresh

theorem three (front : Fixed xs) (size : xs.length = 9)
    (residual : Hit xs 5 s p a owner) (cfg : Hit xs 5 s p d domain) (ledger : Hit xs 5 s p l cash)
    (ad : a ≠ d) (al : a ≠ l) (dl : d ≠ l) : BankOriginal.Unique xs := by
  obtain ⟨j,j₁,j₂,hj,_,rfl⟩ := residual
  obtain ⟨k,k₁,k₂,hk,_,rfl⟩ := cfg
  obtain ⟨u,u₁,u₂,hu,_,rfl⟩ := ledger
  have ne₁ : j ≠ k := fun h => ad (h ▸ rfl)
  have ne₂ : j ≠ u := fun h => al (h ▸ rfl)
  have ne₃ : k ≠ u := fun h => dl (h ▸ rfl)
  intro i member
  have all : i < 6 ∨ i = j ∨ i = k ∨ i = u := by omega
  rcases all with lt|rfl|rfl|rfl
  · exact front i lt
  · exact hj
  · exact hk
  · exact hu

theorem byWidth (front : Fixed xs) (size : xs.length = 9)
    (residual : Hit xs 5 s p a owner) (cfg : Hit xs 5 s p d domain) (ledger : Hit xs 5 s p l cash)
    (ra : s.readU64 (a+ABI.accDataLenOffset) = 100)
    (rd : s.readU64 (d+ABI.accDataLenOffset) = 82)
    (rl : s.readU64 (l+ABI.accDataLenOffset) = 76) : BankOriginal.Unique xs := by
  apply three front size residual cfg ledger
  · intro same;rw [same,rd] at ra;contradiction
  · intro same;rw [same,rl] at ra;contradiction
  · intro same;rw [same,rl] at rd;contradiction

end Program.LaneEndUnique
