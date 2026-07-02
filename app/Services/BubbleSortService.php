<?php

namespace App\Services;

class BubbleSortService
{
    public function sort(array $items): array
    {
        $n = count($items);

        for ($i = 0; $i < $n - 1; $i++) {
            $swapped = false;

            for ($j = 0; $j < $n - $i - 1; $j++) {
                if (strcmp($items[$j], $items[$j + 1]) > 0) {
                    [$items[$j], $items[$j + 1]] = [$items[$j + 1], $items[$j]];
                    $swapped = true;
                }
            }

            if (!$swapped) {
                break;
            }
        }

        return $items;
    }
}
