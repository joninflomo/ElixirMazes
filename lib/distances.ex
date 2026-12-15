defmodule Distances do
  @moduledoc """
  Represents maze cell distances from a starting maze cell calculated using
  Dijkstra’s algorithm.

  ## Fields
    - `root_coord`: Coordinates for the root maze cell from which distances are
    measured.
    - `maze`: The maze for which distances are calculated.
    - `cell_distances`: A map of maps representing the distances from the root
    cell to each cell in the maze.
  """
  @type t :: %__MODULE__{
          root_coord: Coordinate.t(),
          maze: Grid.t(),
          cell_distances: %{non_neg_integer() => %{non_neg_integer() => non_neg_integer()}}
        }
  @enforce_keys [:root_coord, :maze]
  defstruct [:root_coord, :maze, cell_distances: %{}]

  @doc """
  Calculates the distances from the root cell to all other cells in the maze
  using Dijkstra's algorithm.

  ## Parameters
    - maze: The maze for which to calculate distances.
    - root_cell_coord: The coordinates of the root cell.

  Returns a `Distances` struct.
  """
  def calculate(%Grid{} = maze, %Coordinate{} = root_cell_coord) do
    cell_dist_matrix = initialize_matrix(maze.num_rows, maze.num_cols)

    %__MODULE__{
      root_coord: root_cell_coord,
      maze: maze,
      cell_distances: calc_cell_distances(cell_dist_matrix, maze, root_cell_coord)
    }
  end

  @doc """
  Finds the shortest path from the root cell to a goal cell in the maze.

  ## Parameters
    - distances: The `Distances` struct containing the calculated distances within the maze.
    - goal_cell_coord: The coordinates of the goal cell.

  Returns a `Distances` struct representing the path from the root cell to the
  goal cell.
  """
  def find_path(%__MODULE__{} = distances, %Coordinate{} = goal_cell_coord) do
    # Initialize a breadcrumbs matrix to be empty, which will be used to store
    # the path from the goal cell back to the root cell
    path_matrix = initialize_matrix(distances.maze.num_rows, distances.maze.num_cols)

    # Set the distance of the goal cell from the root cell as the starting point
    path_matrix =
      set_distance(
        path_matrix,
        goal_cell_coord,
        get_cell_distance(distances, goal_cell_coord)
      )

    # Recursively work back to the root cell via the shortest distance
    path_matrix = calc_path(distances, path_matrix, goal_cell_coord)

    %__MODULE__{
      root_coord: distances.root_coord,
      maze: distances.maze,
      cell_distances: path_matrix
    }
  end

  @doc """
  Gets the distance from the root cell to the given cell.

  Returns an integer or `nil` if the cell is not valid.
  """
  def get_cell_distance(%__MODULE__{} = distances, %Cell{} = cell),
    do: get_cell_distance(distances.cell_distances, cell.coord)

  def get_cell_distance(%__MODULE__{} = distances, %Coordinate{} = coord),
    do: get_cell_distance(distances.cell_distances, coord)

  def get_cell_distance(%{} = dist, %Coordinate{row: row, col: col}) do
    case Map.get(dist, row) do
      # not found
      nil -> nil
      # found, get the distance value
      row_map -> Map.get(row_map, col)
    end
  end

  # ==========================
  # Internal Functions
  # ==========================

  # Set the distance value for a specific cell in the matrix
  defp set_distance(%{} = distance_matrix, %Coordinate{} = matrix_coord, distance)
       when is_number(distance) do
    put_in(distance_matrix[matrix_coord.row][matrix_coord.col], distance)
  end

  # Set the distance values for a list of cells in the matrix
  defp set_distance(%{} = distance_matrix, [], _value) do
    distance_matrix
  end

  defp set_distance(%{} = distance_matrix, for_cell_coords, distance)
       when is_list(for_cell_coords) and is_number(distance) do
    Enum.reduce(for_cell_coords, distance_matrix, fn coord, acc_matrix ->
      set_distance(acc_matrix, coord, distance)
    end)
  end

  # Filter out coordinates that already have a distance value in the matrix
  defp filter_unset_coords(coord_list, %{} = distance_matrix) when is_list(coord_list) do
    coord_list |> Enum.filter(&(get_cell_distance(distance_matrix, &1) == nil))
  end

  # Find the coordinates of all cells linked to the given list of cell coordinates
  defp find_links(%Grid{} = maze, for_cell_coords) when is_list(for_cell_coords) do
    Enum.flat_map(for_cell_coords, fn coord ->
      Grid.get_cell(maze, coord).links
    end)
    |> Enum.uniq()
  end

  # Calculate the distances for all cells in the maze starting from the root cell
  defp calc_cell_distances(%{} = distance_matrix, %Grid{} = maze, %Coordinate{} = root_cell_coord) do
    apply_distances(distance_matrix, maze, [root_cell_coord], 0)
  end

  # Base case: no more cells to update, return the current distance matrix
  defp apply_distances(%{} = distance_matrix, %Grid{}, [], _) do
    distance_matrix
  end

  # Recursive case: update distances for the given list of cell coordinates
  defp apply_distances(
         %{} = distance_matrix,
         %Grid{} = maze,
         for_cell_coords,
         distance
       ) do
    unset_coords = filter_unset_coords(for_cell_coords, distance_matrix)
    updated_matrix = set_distance(distance_matrix, unset_coords, distance)
    link_coords = find_links(maze, unset_coords)
    apply_distances(updated_matrix, maze, link_coords, distance + 1)
  end

  # Base case: we've reached the root cell
  defp calc_path(
         %__MODULE__{} = _distances,
         %{} = path_matrix,
         %Coordinate{} = current_cell
       )
       when current_cell == path_matrix.root_coord do
    path_matrix
  end

  # Recursive case: find the next cell in the path that has a smaller distance
  # than the current cell
  defp calc_path(
         %__MODULE__{} = distances,
         %{} = path_matrix,
         %Coordinate{} = current_cell
       ) do
    # Search the cells linked to the current one
    curr_dist = get_cell_distance(distances, current_cell)
    linked_cells = Grid.get_cell(distances.maze, current_cell).links

    # Find the one that has a smaller distance than the current cell
    next_cell =
      Enum.find(linked_cells, fn cell ->
        get_cell_distance(distances, cell) < curr_dist
      end)

    if next_cell == nil do
      path_matrix
    else
      # Add the found distance to the path matrix and recurse
      path_matrix =
        set_distance(
          path_matrix,
          next_cell,
          get_cell_distance(distances, next_cell)
        )

      calc_path(distances, path_matrix, next_cell)
    end
  end

  # Initialize a matrix with nil values for all cells
  defp initialize_matrix(num_rows, num_cols) do
    # Outer map's keys are row indices
    Enum.reduce(1..num_rows, %{}, fn row_num, acc_matrix ->
      # Inner map's keys are column indices
      new_row =
        Enum.reduce(1..num_cols, %{}, fn col_num, acc_row ->
          Map.put(acc_row, col_num, nil)
        end)

      Map.put(acc_matrix, row_num, new_row)
    end)
  end
end
